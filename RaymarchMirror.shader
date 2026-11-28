Shader "Learning/RaymarchMirror"
{
    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }

        Pass
        {
            Cull Off

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
            };

            Varyings Vert(float3 positionOS : POSITION)
            {
                Varyings output;
                output.positionCS = TransformObjectToHClip(positionOS);
                output.positionWS = TransformObjectToWorld(positionOS);
                return output;
            }

            // x は表面までの距離、y は材質 ID（1: 球、2: 床）。
            float2 SceneDistance(float3 p)
            {
                float sphere = length(p - float3(0, 0, 4)) - 0.7;
                float floor = p.y + 0.85;
                return sphere < floor ? float2(sphere, 1) : float2(floor, 2);
            }

            int Trace(float3 origin, float3 direction, out float3 hit)
            {
                float t = 0.0;
                for (int step = 0; step < 96 && t < 35.0; ++step)
                {
                    hit = origin + direction * t;
                    float2 sampleValue = SceneDistance(hit);
                    if (sampleValue.x < 0.001)
                        return (int)sampleValue.y;

                    t += sampleValue.x;
                }

                hit = origin + direction * t;
                return 0;
            }
            int TraceAnalytic(float3 origin, float3 direction, out float3 hit)
{
    float closest = 35.0;
    int material = 0;

    // 床。origin.y + direction.y * t = -0.85 を t について解く。
    if (abs(direction.y) > 0.00001)
    {
        float t = (-0.85 - origin.y) / direction.y;
        if (t > 0.001 && t < closest)
        {
            closest = t;
            material = 2;
        }
    }

    // 球。中心からの距離が半径になる t を二次方程式で解く。
    float3 offset = origin - float3(0, 0, 4);
    float b = dot(offset, direction);
    float c = dot(offset, offset) - 0.7 * 0.7;
    float discriminant = b * b - c;

    if (discriminant >= 0.0)
    {
        float root = sqrt(discriminant);
        float t = -b - root;
        if (t <= 0.001)
            t = -b + root;

        if (t > 0.001 && t < closest)
        {
            closest = t;
            material = 1;
        }
    }

    hit = origin + direction * closest;
    return material;
}

int TraceComparison(bool useMarching, float3 origin, float3 direction,
                    out float3 hit)
{
    if (useMarching)
        return Trace(origin, direction, hit);

    return TraceAnalytic(origin, direction, hit);
}
            float3 SphereColor(float3 p)
            {
                float3 normal = normalize(p - float3(0, 0, 4));
                float3 light = normalize(float3(-1, 2, -1));
                float brightness = 0.22 + 0.78 * saturate(dot(normal, light));
                return float3(1.0, 0.24, 0.04) * brightness;
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float3 origin = _WorldSpaceCameraPos;
                float3 direction = normalize(input.positionWS - origin);
                float3 sky = float3(0.30, 0.43, 0.60);

                float3 hit;
                int material = Trace(origin, direction, hit);

                if (material == 1)
                    return half4(SphereColor(hit), 1);

                if (material == 2)
                {
                    float3 normal = float3(0, 1, 0);
                    float3 reflected = reflect(direction, normal);
                    float3 reflectedHit;
                    int reflectedMaterial =
                        Trace(hit + normal * 0.004, reflected, reflectedHit);

                    float3 reflectedColor =
                        reflectedMaterial == 1 ? SphereColor(reflectedHit) : sky;
                    return half4(reflectedColor * 0.8, 1);
                }

                return half4(sky, 1);
            }
            ENDHLSL
        }
    }
}