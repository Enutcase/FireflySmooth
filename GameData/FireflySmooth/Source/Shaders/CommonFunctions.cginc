// From Firefly 1.0.6 by M1rageDev (GPL 3.0), https://github.com/M1rageDev/Firefly
// Modified for Firefly Smooth, December 2026.
Texture2D _AirstreamTex;
SamplerState sampler_AirstreamTex;

Texture2D _NoiseTex;
SamplerState sampler_NoiseTex;

Texture2D _DitherTex;
SamplerState sampler_DitherTex;

float _EntryStrength;

float3 _ModelScale;
float3 _EnvelopeScaleFactor;
float3 _Velocity;
float4x4 _AirstreamVP;

float Shadow(float3 airstreamNDC, float bias, float shadowStrength)
{
	if (airstreamNDC.x < -1.0f || airstreamNDC.x > 1.0f || airstreamNDC.y < -1.0f || airstreamNDC.y > 1.0f) 
	{
		return 1;
	}
		
	float2 uv = airstreamNDC.xy * 0.5 + 0.5;
	float3 lpos = airstreamNDC;
	
	#ifndef UNITY_REVERSED_Z
		lpos.z = -lpos.z * 0.5 + 0.5;
	#endif
	
	#if UNITY_UV_STARTS_AT_TOP
		uv.y = 1 - uv.y;
	#endif
	
	lpos.x = lpos.x / 2 + 0.5;
	lpos.y = lpos.y / -2 + 0.5;
	lpos.z -= bias;
		
	// Tent-weighted 6x6 lookup around the exact sample point. The weights slide with the position,
	// so the result has no texel steps (the stock 5x5 count snapped to whole texels).
	float2 texel = uv * 512.0 - 0.5;
	float2 base = floor(texel);
	float2 f = texel - base;
	float sum = 0;
	float total = 0;
	for (int y = -2; y <= 3; y++)
	{
		for (int x = -2; x <= 3; x++)
		{
			float2 d = abs(float2(x, y) - f) / 3.0;
			float w = saturate(1 - d.x) * saturate(1 - d.y);
			float sampled = _AirstreamTex.SampleLevel(sampler_AirstreamTex, (base + float2(x, y) + 0.5) / 512.0, 0).r;
			sum += w * ((sampled <= lpos.z) ? 1.0 : 0.0);
			total += w;
		}
	}
	float shadow = sum / total;
	return saturate(shadow + 1 - shadowStrength);
}

float3 TransformObjectToWorld(float3 v) 
{
	return mul(unity_ObjectToWorld, float4(v, 1.0));
}

float3 TransformWorldToObject(float3 v) 
{
	return mul(unity_WorldToObject, float4(v, 1.0));
}

float3 GetAirstreamNDC(float3 positionOS)
{
	float3 positionWS = TransformObjectToWorld(positionOS);

	float4 airstreamPosition = mul(_AirstreamVP, float4(positionWS, 1));
	return airstreamPosition.xyz / airstreamPosition.w;
}

float Noise(float2 uv, int channel)
{
	return _NoiseTex.SampleLevel(sampler_NoiseTex, uv + float2(_Time.x*14, _Time.x*7), 0)[channel];
}

float NoiseStatic(float2 uv, int channel)
{
	return _NoiseTex.SampleLevel(sampler_NoiseTex, uv, 0)[channel];
}

float Fresnel(float3 normal, float3 viewDir, float power) 
{
	return pow((1.0 - saturate(dot(normalize(normal), normalize(viewDir)))), power);
}

// Airstream position pushed three shadow texels out along the normal. Walls parallel to the airflow
// otherwise sample exactly on their own silhouette, which gives hatching and random gaps.
float4 OffsetAirstreamNDC(float3 positionWS, float3 normalWS)
{
	float texelWorld = (2.0 / 512.0) / max(length(_AirstreamVP[0].xyz), 1e-6);
	float4 p = mul(_AirstreamVP, float4(positionWS + normalWS * texelWorld * 3.0, 1));
	return float4(p.xyz / p.w, p.w);
}
