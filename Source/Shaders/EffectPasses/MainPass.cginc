// From Firefly 1.0.6 by M1rageDev (GPL 3.0), https://github.com/M1rageDev/Firefly
// Modified for Firefly Smooth, December 2026.
float _FxState;
float _AngleOfAttack;
int _Hdr;
int _UnityEditor = 0;
int _VertexSamples = 3;

float _LengthMultiplier;

float _TrailAlphaMultiplier;
float _BlueMultiplier;
float _SideMultiplier;
float _OpacityMultiplier;
float _WrapOpacityMultiplier;
float _WrapFresnelModifier;
float _StreakProbability;
float _StreakThreshold;

float4 _SecondaryColor;
float4 _PrimaryColor;
float4 _TertiaryColor;
float4 _StreakColor;
float4 _LayerColor;
float4 _LayerStreakColor;

float2 _RandomnessFactor;  // factor deciding the streak randomness, should be high for asteroids and low for anything else

struct VS_INPUT
{
	float4 position : POSITION;
	float3 normal : NORMAL;

	float2 uv : TEXCOORD0;
};

struct GS_INPUT
{
	float4 position : POSITION;
	float3 normal : NORMAL;

	float2 uv : TEXCOORD0;

	float3 positionWS : TEXCOORD3;
	float4 airstreamNDC : TEXCOORD4;
	float3 velocityOS : TEXCOORD5;
	float3 normalOS : TEXCOORD6;
	float3 viewDir : TEXCOORD7;
}; 

struct GS_DATA
{
	float4 position : SV_POSITION;
	half4 color : COLOR;

	float3 positionWS : TEXCOORD1;
	float3 positionOS : TEXCOORD2;
	float4 screenPos : TEXCOORD4;
				
	float2 trailPos : TEXCOORD6;
				
	float layer : TEXCOORD7;
	float4 airstreamNDC : TEXCOORD8;
};

// Creates a vertex instance that can be added to a triangle stream
GS_DATA CreateVertex(float3 pos, float layer, float4 airstreamNDC, float trailPosX, float trailPosY, half4 color, half a) 
{
	GS_DATA o;

	o.position = UnityObjectToClipPos(pos);
	o.color = color;
	o.color.a = a;

	o.positionWS = TransformObjectToWorld(pos);
	o.positionOS = pos;
	o.screenPos = o.position;
				
	o.trailPos = float2(trailPosX, trailPosY);
				
	o.layer = layer;
				
	o.airstreamNDC = airstreamNDC;

	return o;
}
			
GS_INPUT gs_vert(VS_INPUT IN)
{
	GS_INPUT OUT;

	// get normal in WS and OS
	OUT.normal = UnityObjectToWorldNormal(IN.normal);
	OUT.normalOS = normalize(IN.normal);

	// scale vertex
	OUT.position = IN.position * float4(_EnvelopeScaleFactor, 1);

	OUT.uv = IN.uv;

	OUT.positionWS = TransformObjectToWorld(OUT.position.xyz);

	// get the airstream position
	OUT.airstreamNDC = OffsetAirstreamNDC(OUT.positionWS, OUT.normal);

	// object space velocity
	OUT.velocityOS = normalize(UnityWorldToObjectDir(_Velocity));
				
	OUT.viewDir = WorldSpaceViewDir(IN.position);

	return OUT;
}

// Everything a hull vertex contributes to the trail. It depends on that vertex only, never on the
// triangle it is reached through, so neighbouring segments meet with equal position, colour and
// opacity and the trail reads as one sheet.
struct TRAIL_POINT
{
	float3 base;
	float3 middle;
	float3 end;
	float3 wrapBase;
	float3 wrapMiddle;
	float3 wrapEnd;
	float4 col;
	float4 middleCol;
	float4 endCol;
	float4 wrapMiddleCol;
	float4 wrapEndCol;
	float alpha;
	float wrapAlpha;
	float weight;  // how much of the sheet is left here, 0-1; the pixel shader scales its noise with it
};

// Matched to the light Firefly 1.0.6 gives off. It draws up to three wide, overlapping sheets for each
// triangle; one sheet that meets its neighbours edge to edge has to be stronger to look the same.
#ifndef TRAIL_GAIN
#define TRAIL_GAIN 2.0   // opacity of the sheets
#endif
#ifndef NOISE_GAIN
#define NOISE_GAIN 5.5   // the moving streaks inside them
#endif
#ifndef FACE_KEEP
#define FACE_KEEP 1.0    // how much is left of sheets in front of the hull; below 1 parts look bare
#endif
#ifndef EVEN
#define EVEN 0.6         // below 1 evens out long tanks and small detailed parts
#endif
#ifndef AFT_GAIN
#define AFT_GAIN 1.5     // faces that look away from the airflow; a capsule's whole wake comes from these
#endif
#ifndef WRAP_WIDE
#define WRAP_WIDE 1.0    // metres the haze layer widens to each side by its end; without it the wake falls apart into thin beams
#endif
#ifndef WRAP_GAIN
#define WRAP_GAIN 0.55   // opacity of the haze layer
#endif

TRAIL_POINT BuildPoint(GS_INPUT v, float entrySpeed)
{
	TRAIL_POINT p;
	float3 pos = v.position.xyz;

	float velDot = dot(-v.normal, _Velocity);
	float occlusion = Shadow(v.airstreamNDC.xyz, -0.003, 1);
	float gate = smoothstep(-0.16, -0.04, velDot) * smoothstep(0.45, 0.9, occlusion);

	// Noise position without the texture coordinate: those jump at seams and split the sheet there
	float2 q = (pos.xy + pos.z * float2(0.37, 0.61)) / _ModelScale.y;
	float n = Noise(q * 0.2, 1);
	float vertNoise = Noise(q * 0.2 + _Time.x, 0);
	float streakNoise1 = Noise(q * 0.2 - _Time.y * (1 - _RandomnessFactor.x), 1 + round(_RandomnessFactor.x));
	float streakNoise2 = Noise(q * 0.2 - _Time.x, 1);

	// lengths
	float baseLength = _EntryStrength * 0.0013;
	float maxBaseLength = 5.2;  // 4000 * 0.0013
	float effectLength = (baseLength + n * n * baseLength * 5) * _LengthMultiplier;
	float middleLength = effectLength * 0.2;
	float middleNormalMultiplier = 0.23 + lerp(0.1 * _FxState, 0, saturate((entrySpeed - 0.2) * 4));
	float maxEffectLength = (maxBaseLength * 6) * _LengthMultiplier;
	effectLength *= _ModelScale.y;
	middleLength *= _ModelScale.y;

	// outward spread
	float normalMultiplier = 0.8 * pow(_LengthMultiplier, lerp(5, 1, saturate(_LengthMultiplier))) + lerp(2 * _LengthMultiplier * _FxState, 0, saturate((entrySpeed - 0.2) * 4));
	normalMultiplier *= _ModelScale.x;

	// colours
	float4 col = lerp(_PrimaryColor, _SecondaryColor, vertNoise * 0.3);
	float4 middleCol = lerp(col, _SecondaryColor, 0.5);
	float4 endCol = lerp(_SecondaryColor, _TertiaryColor, clamp(entrySpeed, 0, 1.7));
	endCol = lerp(middleCol, endCol, _Hdr);

	float alpha = saturate(entrySpeed / 0.025) * (0.004 * _TrailAlphaMultiplier + vertNoise * 0.004);

	// mach effects: white at low speed
	float t = saturate(entrySpeed / 0.25 - 1);
	float interpolation = saturate(t + _FxState);
	col = lerp(1, col, interpolation);
	middleCol = lerp(1, middleCol, interpolation);
	endCol = lerp(1, endCol, interpolation);
	float aoa = pow(saturate(_AngleOfAttack / 20), 4);
	alpha *= saturate(aoa + t + 0.5);

	// fresnel
	float3 viewDir = normalize(v.viewDir);
	float vertFresnel = Fresnel(v.normal, v.viewDir, 2);
	alpha *= saturate(vertFresnel + 0.5 + vertNoise * 0.3) * gate;
	p.weight = gate;

	// Sheets that would cover the hull itself are thinned; the ones that form the outline stay
	float facing = saturate(dot(v.normal, viewDir));
	float thin = lerp(1, FACE_KEEP, smoothstep(0.2, 0.7, facing));
	alpha *= thin;
	p.weight *= thin;

	// streaks, blended in instead of switched per triangle
	float streak = smoothstep(0.69, 0.77, streakNoise1 + _StreakProbability) * step(0.5 + _StreakThreshold, entrySpeed);
	float4 streakColor = lerp(float4(4, 1, 1, 1), float4(1, 4, 1, 1), streakNoise2);
	float4 trailStreak = lerp(_StreakColor, streakColor, _RandomnessFactor.x);
	col = lerp(col, trailStreak, streak);
	middleCol = lerp(middleCol, trailStreak, streak);
	endCol = lerp(endCol, trailStreak, streak);
	effectLength *= 1 + streak;
	alpha *= 1 + streak;

	p.col = col;
	p.middleCol = middleCol;
	p.endCol = endCol;

	float3 back = -v.velocityOS;
	float3 spread = v.normalOS * normalMultiplier * entrySpeed;
	p.base = pos;
	p.middle = pos + back * middleLength + spread * middleNormalMultiplier;
	p.end = pos + back * effectLength + spread;

	// fade out where the sheet would run into another part
	float clearance = smoothstep(0.5, 0.95, Shadow(GetAirstreamNDC(lerp(p.base, p.middle, lerp(0.5, 0.1, saturate(entrySpeed - 0.5)))) , -0.003, 1));
	alpha *= lerp(clearance, 1, smoothstep(0.02, 0.1, abs(velDot)) * 0.5);
	p.alpha = alpha;

	// wrap layer
	float wrapSpeed = clamp(entrySpeed, 0, 1);
	float wrapFresnel = Fresnel(v.normal, v.viewDir, 1);
	wrapFresnel += (1 - wrapFresnel) * _WrapFresnelModifier;
	middleLength = clamp(middleLength, 0, maxEffectLength * 0.2);
	effectLength = clamp(effectLength * 3.4 * clamp(wrapSpeed, 0, 0.6) * _FxState, 0, maxEffectLength * 1.6);
	normalMultiplier = -2.325 * saturate(pow(_LengthMultiplier, 3)) * _ModelScale.x;
	spread = v.normalOS * normalMultiplier * wrapSpeed;
	p.wrapAlpha = alpha * 0.5 * wrapFresnel * min(wrapSpeed, 0.7) * _FxState;
	float4 wrapStreak = lerp(_LayerStreakColor, streakColor, _RandomnessFactor.y);
	p.wrapMiddleCol = lerp(_LayerColor, wrapStreak, streak);
	p.wrapEndCol = lerp(lerp(_LayerColor, _SecondaryColor, 0.5), wrapStreak, streak);
	p.wrapBase = pos + back * 0.05 * _LengthMultiplier * _ModelScale.y;
	p.wrapMiddle = p.wrapBase + back * middleLength + spread * 0.05;
	p.wrapEnd = p.wrapBase + back * effectLength + spread;
	return p;
}

[maxvertexcount(12)]
void gs_geom(triangle GS_INPUT vertex[3], inout TriangleStream<GS_DATA> triStream)
{
	// don't draw anything if the speed is low enough
	if (_EntryStrength < 50) return;

	float entrySpeed = _EntryStrength / 4000 - 0.08 * _FxState;

	// One segment per triangle, always from the edge that lies most across the airflow. The stock
	// choice followed the vertex order of the mesh, so some facets got two segments and some none.
	float3 e0 = vertex[1].position.xyz - vertex[0].position.xyz;
	float3 e1 = vertex[2].position.xyz - vertex[1].position.xyz;
	float3 e2 = vertex[0].position.xyz - vertex[2].position.xyz;
	float3 vel = vertex[0].velocityOS;
	float3 across = float3(length(cross(normalize(e0), vel)), length(cross(normalize(e1), vel)), length(cross(normalize(e2), vel)));
	uint i = 0;
	if (across.y > across.x && across.y >= across.z) i = 1;
	else if (across.z > across.x) i = 2;
	uint j = (i + 1) % 3;

	TRAIL_POINT a = BuildPoint(vertex[i], entrySpeed);
	TRAIL_POINT b = BuildPoint(vertex[j], entrySpeed);
	if (max(a.alpha, b.alpha) < 1e-5) return;

	// Opacity follows how much hull length the triangle covers along the airflow, so a finely
	// divided wall is not brighter than a coarse one. All triangles of one ring share this value.
	float3 along = float3(dot(vertex[0].position.xyz, vel), dot(vertex[1].position.xyz, vel), dot(vertex[2].position.xyz, vel));
	float extent = max(along.x, max(along.y, along.z)) - min(along.x, min(along.y, along.z));
	float edgeLength = (length(e0) + length(e1) + length(e2)) / 3;
	float aft = saturate(-dot(vertex[i].normal, _Velocity));
	float size = clamp(max(extent, edgeLength * aft * AFT_GAIN) / _ModelScale.y / 0.05, 0.1, 40);
	float density = pow(size / 12, EVEN) * 12 * TRAIL_GAIN;
	a.alpha *= density; b.alpha *= density;
	a.wrapAlpha *= density * WRAP_GAIN; b.wrapAlpha *= density * WRAP_GAIN;
	float cover = saturate(size / 4);
	float4 ndcA = float4(vertex[i].airstreamNDC.xyz, a.weight * cover);
	float4 ndcB = float4(vertex[j].airstreamNDC.xyz, b.weight * cover);

	triStream.Append(CreateVertex(a.base, 0, ndcA, 0, 0, a.col, a.alpha));
	triStream.Append(CreateVertex(b.base, 0, ndcB, 1, 0, b.col, b.alpha));
	triStream.Append(CreateVertex(a.middle, 0, ndcA, 0, 0.5, a.middleCol, a.alpha));
	triStream.Append(CreateVertex(b.middle, 0, ndcB, 1, 0.5, b.middleCol, b.alpha));
	triStream.Append(CreateVertex(a.end, 0, ndcA, 0, 1, a.endCol, 0));
	triStream.Append(CreateVertex(b.end, 0, ndcB, 1, 1, b.endCol, 0));
	triStream.RestartStrip();

	// As in stock, the wrap layer is always emitted and marked for the pixel shader to drop
	float discardWrap = (_FxState < 0.6) ? 2.0 : 0.0;
	float3 side = b.base - a.base;
	side -= vel * dot(side, vel);
	side *= WRAP_WIDE * _ModelScale.x * saturate(entrySpeed / 0.65) / max(length(side), 1e-4);
	a.wrapMiddle -= side * 0.4; b.wrapMiddle += side * 0.4;
	a.wrapEnd -= side; b.wrapEnd += side;
	triStream.Append(CreateVertex(a.wrapBase, 1 - discardWrap, ndcA, 0, 0, _PrimaryColor, a.wrapAlpha));
	triStream.Append(CreateVertex(b.wrapBase, 1 - discardWrap, ndcB, 1, 0, _PrimaryColor, b.wrapAlpha));
	triStream.Append(CreateVertex(a.wrapMiddle, 1 - discardWrap, ndcA, 0, 0.5, a.wrapMiddleCol, a.wrapAlpha));
	triStream.Append(CreateVertex(b.wrapMiddle, 1 - discardWrap, ndcB, 1, 0.5, b.wrapMiddleCol, b.wrapAlpha));
	triStream.Append(CreateVertex(a.wrapEnd, 1 - discardWrap, ndcA, 0, 1, a.wrapEndCol, 0));
	triStream.Append(CreateVertex(b.wrapEnd, 1 - discardWrap, ndcB, 1, 1, b.wrapEndCol, 0));
	triStream.RestartStrip();
}

half4 gs_frag(GS_DATA IN) : SV_Target
{
	float4 c = IN.color;
	
	// first of all, clip the pixel if it's marked as discarded (layer < 0)
	clip(IN.layer);
	
	float entrySpeed = _EntryStrength / 4000 - 0.08 * _FxState;
	float speedScalar = saturate(lerp(0, 2.5, entrySpeed));
				
	// fragment angle
	// Measured around the part's own axis and scaled to whole turns, so the noise has no seam
	float2 circleCoord = GetAirstreamNDC(IN.positionOS).xy - GetAirstreamNDC(float3(0, 0, 0)).xy;
	float angle = atan2(circleCoord.y, circleCoord.x + 1e-7) / 6.2831853 * 6;
				
	// position along the trail in various configurations, used to scale the noise
	float2 trailPos = 1 - IN.trailPos;
	float trailPosScalar0 = pow(trailPos.y, 2);
	float trailPosScalar1 = 0.2;
	float trailPosScalar = lerp(trailPosScalar0, trailPosScalar1, IN.layer);
	float invTrailPosScalar = 1 - trailPosScalar;
				
	// calculate the scroll and uv
	float2 scrollScale = float2(lerp(0.6, 0.1, IN.layer), lerp(-8, -0.2, IN.layer));
	float2 timeOffset = float2(_Time.y * scrollScale.x, _Time.y * scrollScale.y * (entrySpeed + 0.5));
	float2 scale0 = float2(0.1, 2);
	float2 scale1 = float2(lerp(1, 0.2, trailPosScalar0 + 0.5), lerp(1, 0.1, trailPosScalar0 + 0.5));
	float2 uv = lerp(scale0, scale1, IN.layer) * float2(0, trailPos.y) + float2(angle, 0) - timeOffset;  // no trailPos.x: it restarts at every segment
				
	// sample the noise, scale it with the entry speed and the position along the trail
	float noise = NoiseStatic(uv, lerp(3, 2, IN.layer)) * speedScalar * trailPosScalar;
	float noiseSign = lerp(1, -1, IN.layer);
				
	// clamp the noise so it doesn't go below 0
	noise = max(0, noise);
				
	// define the opacity for both effect layers
	float alpha0 = saturate(c.a + noise * 0.05 * NOISE_GAIN * IN.airstreamNDC.w);
	float alpha1 = saturate(c.a - (noise * c.a * 7));
				
	// opacity multiplier for both layers
	float scalar0 = (0.1 + invTrailPosScalar * 0.05);
	float scalar1 = 1 - trailPosScalar0;
				
	// set the fragment alpha to the new opacity with noise
	c.a = lerp(alpha0, alpha1, IN.layer) * lerp(scalar0, scalar1, IN.layer) * _OpacityMultiplier * lerp(1.0, _WrapOpacityMultiplier, IN.layer);
				
	// doing alpha blending before Unity can clamp the colors to LDR (if not in HDR mode)
	float c_a = saturate(c.a);
	c.rgb *= lerp(c_a * 1.3, 1.0, _Hdr);
	c.a = lerp(1, c_a, _Hdr);
				
	// dithering to reduce banding in SDR
	float DitheringGrain = 0.5 / 255.0;
	float dither = _DitherTex.SampleLevel(sampler_DitherTex, IN.screenPos.xy / _ScreenParams.xy * 500 + _Time.x, 0).r * trailPos.y;
	float3 cd = lerp(c.rgb, dither, DitheringGrain);
	c.rgb = lerp(cd + (-DitheringGrain / 4), c.rgb, _Hdr);

	return c;
}