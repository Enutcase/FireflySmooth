// Minimal stand-in for Unity's UnityCG.cginc with the exact buffer layout Firefly 1.0.6 was compiled with.
#define UNITY_REVERSED_Z 1
#define UNITY_UV_STARTS_AT_TOP 1
float4 _LightColor0; float4 _SpecColor;
cbuffer UnityPerCamera : register(b1) { float4 _Time : packoffset(c0); float3 _WorldSpaceCameraPos : packoffset(c4); float4 _ProjectionParams : packoffset(c5); float4 _ScreenParams : packoffset(c6); };
cbuffer UnityPerDraw : register(b2) { float4x4 unity_ObjectToWorld : packoffset(c0); float4x4 unity_WorldToObject : packoffset(c4); };
cbuffer UnityPerFrame : register(b3) { float4x4 unity_MatrixVP : packoffset(c17); };
float4 UnityObjectToClipPos(float3 p){ return mul(unity_MatrixVP, mul(unity_ObjectToWorld, float4(p,1))); }
float3 UnityObjectToWorldNormal(float3 n){ return normalize(mul(n, (float3x3)unity_WorldToObject)); }
float3 UnityWorldToObjectDir(float3 d){ return normalize(mul((float3x3)unity_WorldToObject, d)); }
float3 WorldSpaceViewDir(float4 v){ return _WorldSpaceCameraPos - mul(unity_ObjectToWorld, v).xyz; }
float4 ComputeScreenPos(float4 p){ float4 o = p*0.5f; o.xy = float2(o.x, o.y*_ProjectionParams.x)+o.w; o.zw = p.zw; return o; }
