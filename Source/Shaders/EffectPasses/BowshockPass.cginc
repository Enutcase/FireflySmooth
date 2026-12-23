// From Firefly 1.0.6 by M1rageDev (GPL 3.0), https://github.com/M1rageDev/Firefly
// Modified for Firefly Smooth, December 2026.
float4 _ShockwaveColor;
float _LengthMultiplier;

int _DisableBowshock;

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
	float3 airstreamNDC : TEXCOORD4;
	float3 velocityOS : TEXCOORD5;
	float3 normalOS : TEXCOORD6;
	float3 viewDir : TEXCOORD7;
}; 

struct GS_DATA
{
	float4 position : SV_POSITION;
	half4 color : COLOR;

	float3 positionWS : TEXCOORD1;
};
			
// Creates a vertex instance that can be added to a triangle stream
GS_DATA CreateVertex(float3 pos, half4 color, half a) 
{
	GS_DATA o;

	o.position = UnityObjectToClipPos(pos);
	o.color = color;
	o.color.a = a;

	o.positionWS = TransformObjectToWorld(pos);

	return o;
}

GS_INPUT gs_vert(VS_INPUT IN)
{
	GS_INPUT OUT;

	// scaled position
	OUT.position = IN.position * float4(_EnvelopeScaleFactor, 1.0);
	OUT.positionWS = TransformObjectToWorld(OUT.position.xyz);

	// world and object space normal
	OUT.normal = normalize(UnityObjectToWorldNormal(IN.normal));
	OUT.normalOS = normalize(IN.normal);

	OUT.uv = IN.uv;

	// airstream position
	OUT.airstreamNDC = OffsetAirstreamNDC(OUT.positionWS, OUT.normal).xyz;

	// object space velocity
	OUT.velocityOS = UnityWorldToObjectDir(normalize(_Velocity));
				
	OUT.viewDir = WorldSpaceViewDir(IN.position);

	return OUT;
}

#ifndef SHOCK_GAIN
#define SHOCK_GAIN 4.5
#endif
#ifndef BOWL_GAIN
#define BOWL_GAIN 1.5
#endif
#ifndef LEDGE_LO
#define LEDGE_LO 0.02   // metres; higher values also removed the slim triangles of nose cones
#define LEDGE_HI 0.08
#endif

struct SHOCK_POINT
{
	float3 base;
	float3 middle;
	float3 end;
	float alpha;
	float bowlAlpha;
	float4 bowlColor;
};

// As in the trail pass: every value belongs to the vertex, so neighbouring triangles match
SHOCK_POINT BuildPoint(GS_INPUT v, float entrySpeed, float scaledEntrySpeed, float baseLength)
{
	SHOCK_POINT p;
	float3 pos = v.position.xyz;
	float occlusion = smoothstep(0.45, 0.9, Shadow(v.airstreamNDC, -0.003, 1));
	float facing = dot(v.normal, _Velocity);

	float2 q = (pos.xy + pos.z * float2(0.37, 0.61)) / _ModelScale.y * 0.2;
	float noise = Noise(q, 1) * baseLength * Noise(q, 2) * 10;

	float effectLength = abs((baseLength + noise * 0.3) * scaledEntrySpeed * 1.5 * _ModelScale.y);
	float sideLength = abs((3 + noise) * scaledEntrySpeed * 0.9 * _ModelScale.y);

	float f1 = Fresnel(v.normal, v.viewDir, 1);
	float f3 = Fresnel(v.normal, v.viewDir, 3);
	float vertFresnel = f1 * Fresnel(-v.normal, v.viewDir, 1) - (f3 - 0.3) - (1 - f1 - 0.8);

	float3 offset = v.velocityOS * 0.4 * entrySpeed * _ModelScale.y;
	p.base = pos + offset * 1.1;
	p.middle = p.base + v.normalOS * effectLength * 0.54 - v.velocityOS * sideLength * 0.45;
	p.end = p.base + v.normalOS * effectLength - v.velocityOS * sideLength;
	p.alpha = 0.01 * scaledEntrySpeed * saturate(pow(abs(vertFresnel), 3)) * smoothstep(0.35, 0.55, abs(vertFresnel));
	p.alpha *= occlusion * smoothstep(0.0, 0.06, facing) * (1 - smoothstep(0.3, 0.45, facing));

	// the "bowl": fades in with the angle to the airflow instead of switching whole triangles
	float fresnel = Fresnel(v.normal, v.viewDir, 2);
	p.bowlAlpha = 0.85 * fresnel * scaledEntrySpeed * (1 - fresnel) * occlusion * smoothstep(0.2, 0.5, facing);
	p.bowlColor = _ShockwaveColor * saturate(facing) + fresnel * 0.6;
	return p;
}

[maxvertexcount(9)]
void gs_geom(triangle GS_INPUT vertex[3], inout TriangleStream<GS_DATA> triStream)
{
	if (_EntryStrength < 1000 || _DisableBowshock > 0) return;

	float clampedEntrySpeed = min(_EntryStrength, 2300);
	float entrySpeed = min(_EntryStrength / 4000, 0.57);
	float scaledEntrySpeed = lerp(0, entrySpeed + 0.55, saturate((entrySpeed - 0.32) * 2));
	float baseLength = clampedEntrySpeed * 0.0005;

	SHOCK_POINT p[3];
	int n;
	[unroll] for (n = 0; n < 3; n++) p[n] = BuildPoint(vertex[n], entrySpeed, scaledEntrySpeed, baseLength);

	float3 e0 = vertex[1].position.xyz - vertex[0].position.xyz;
	float3 e1 = vertex[2].position.xyz - vertex[1].position.xyz;
	float3 e2 = vertex[0].position.xyz - vertex[2].position.xyz;

	// Narrow ledges (separator rims, bolts) are too small to hold a shock of their own
	float width = length(cross(e0, e1)) / max(length(e0), max(length(e1), length(e2))) / _ModelScale.y;

	float ledge = smoothstep(LEDGE_LO, LEDGE_HI, width);

	float3 offset = vertex[0].velocityOS * 0.4 * entrySpeed * _ModelScale.y;
	if (max(p[0].bowlAlpha, max(p[1].bowlAlpha, p[2].bowlAlpha)) * ledge > 1e-4)
	{
		[unroll] for (n = 0; n < 3; n++) triStream.Append(CreateVertex(vertex[n].position.xyz + offset, p[n].bowlColor, p[n].bowlAlpha * ledge * BOWL_GAIN));
		triStream.RestartStrip();
	}

	float3 vel = vertex[0].velocityOS;
	float3 across = float3(length(cross(normalize(e0), vel)), length(cross(normalize(e1), vel)), length(cross(normalize(e2), vel)));
	uint i = 0;
	if (across.y > across.x && across.y >= across.z) i = 1;
	else if (across.z > across.x) i = 2;
	SHOCK_POINT a = p[i];
	SHOCK_POINT b = p[(i + 1) % 3];
	if (max(a.alpha, b.alpha) < 1e-6) return;
	float edgeMul = clamp((length(e0) + length(e1) + length(e2)) / 3 / _ModelScale.y / 0.1, 0.1, 1) * ledge;
	a.alpha *= edgeMul * SHOCK_GAIN; b.alpha *= edgeMul * SHOCK_GAIN;

	triStream.Append(CreateVertex(a.base, _ShockwaveColor, a.alpha));
	triStream.Append(CreateVertex(b.base, _ShockwaveColor, b.alpha));
	triStream.Append(CreateVertex(a.middle, _ShockwaveColor, a.alpha * 0.6));
	triStream.Append(CreateVertex(b.middle, _ShockwaveColor, b.alpha * 0.6));
	triStream.Append(CreateVertex(a.end, _ShockwaveColor, 0));
	triStream.Append(CreateVertex(b.end, _ShockwaveColor, 0));
	triStream.RestartStrip();
}

half4 gs_frag(GS_DATA IN) : SV_Target
{
	float4 c = IN.color;
				
	// Doing alpha blending before Unity can clamp the colors to SDR (if not in HDR mode)
	c.rgb *= c.a;
	c.a = 1;
				
	return c;
}