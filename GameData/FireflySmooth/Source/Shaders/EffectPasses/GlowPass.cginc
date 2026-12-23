// From Firefly 1.0.6 by M1rageDev (GPL 3.0), https://github.com/M1rageDev/Firefly
// Modified for Firefly Smooth, December 2026.
struct VS_INPUT
{
	float4 position : POSITION;
	float3 normal : NORMAL;
};

struct FS_INPUT
{
	float4 position : SV_POSITION;
	float3 normal : NORMAL;
				
	float4 screenPos : TEXCOORD2;
	float3 worldPosition : TEXCOORD3;
	float4 airstreamNDC : TEXCOORD4;
	float3 viewDir : TEXCOORD5;
};

float _Hdr;
int _UnityEditor;
			
float4 _GlowColor;
float4 _HotGlowColor;
float4 _TertiaryColor;

float _GlowMultiplier;

float _BlueMultiplier;
			
float _FxState;

float4 GetEntryColor(float4 heat, float4 blue, float strength)
{
	float whiteRatio = strength / 0.25;

	float4 col = lerp(heat, blue, strength);

	if (whiteRatio < 2)
	{
		float t = saturate(whiteRatio - 1);

		col = lerp(1, col, t + _FxState);
	}

	return col;
}

FS_INPUT vert(VS_INPUT IN)
{
	FS_INPUT OUT;


	// World space normal
	OUT.normal = UnityObjectToWorldNormal(IN.normal);

	// Position in clip space
	// The glow sits on the real surface, pulled slightly towards the camera. The stock envelope scale
	// moved it off the hull, which doubled every ridge into a floating line.
	float3 surfaceWS = TransformObjectToWorld(IN.position.xyz);
	float3 toCamera = _WorldSpaceCameraPos - surfaceWS;
	OUT.position = mul(unity_MatrixVP, float4(surfaceWS + toCamera * 0.0015 + normalize(toCamera) * 0.01, 1));

	// Screen POSITION
	OUT.screenPos = ComputeScreenPos(OUT.position);
	OUT.screenPos = OUT.screenPos / OUT.screenPos.w;
				
	// Calculating the clip position on the airstream camera
	OUT.worldPosition = TransformObjectToWorld(IN.position.xyz);
	OUT.airstreamNDC = OffsetAirstreamNDC(OUT.worldPosition, OUT.normal);
				
	// View dir
	OUT.viewDir = WorldSpaceViewDir(IN.position);

	return OUT;
}

half4 frag(FS_INPUT IN) : SV_Target
{
	// Occlusion
	float shadow = Shadow(IN.airstreamNDC, -0.003, 1);

	// Acquiring the alpha
	float entrySpeed = saturate(_EntryStrength / 4000);
	float whiteRatio = saturate(entrySpeed / 0.42);  // white when below 1680
	float faintRatio = saturate(entrySpeed / 0.5) / 2;

	float rawDot = saturate(dot(normalize(IN.normal), _Velocity));
	shadow *= lerp(0.42, 1, smoothstep(0.05, 0.7, rawDot));  // stock lit slanted walls about half, through its shadow noise
	float velDot = saturate(rawDot + 0.2);

	// Ledges seen edge-on are thinner than a pixel and broke up into dashes
	float3 face = normalize(cross(ddx(IN.worldPosition), ddy(IN.worldPosition)));  // true face direction, ledge normals are often rounded off
	float edgeOn = lerp(1, smoothstep(0.25, 0.7, abs(dot(face, normalize(IN.viewDir)))), smoothstep(0.35, 0.65, abs(dot(face, _Velocity))));

	float alpha = edgeOn * saturate(shadow * whiteRatio * _GlowMultiplier * velDot * _FxState);
				
	// Entry heat color
	float3 entryHeat = GetEntryColor(_GlowColor, _HotGlowColor, (entrySpeed + _BlueMultiplier)) * shadow * velDot * lerp(0, 4, faintRatio);
				
	// Output
	//clip(DitherTexture(alpha, IN.screenPos.xy));
	entryHeat = lerp(entryHeat * alpha, entryHeat, _Hdr);  // perform alpha blending before the color is clamped to SDR
	return float4(entryHeat, alpha);
}