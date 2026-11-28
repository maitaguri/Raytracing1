Shader "Learning/IridescentWaterCube"
{
    Properties
    {
        _WaterRipple ("Water Ripple", Range(0, 1)) = 0.35
        _Iridescence ("Iridescence", Range(0, 1)) = 0.65
    }

    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" "RenderType" = "Opaque" }

        Pass
        {
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float _WaterRipple;
                float _Iridescence;
            CBUFFER_END

            static const float WaterHeight = -1.02;
            static const float MaxDistance = 55.0;
            static const float HitEpsilon = 0.0015;
            static const float3 CubeCenter = float3(0, 0.20, 4.3);
            static const float3 SunDirection = float3(-0.887, 0.28, 0.367);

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

            float BoxDistance(float3 p, float3 halfSize)
            {
                float3 q = abs(p) - halfSize;
                return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
            }

            float3 CubeSpace(float3 worldPosition)
            {
                float3 p = worldPosition - CubeCenter;
                // Rotate the cube around Y so two faces are visible.
                return float3(0.901 * p.x - 0.434 * p.z, p.y,
                              0.434 * p.x + 0.901 * p.z);
            }

            float CubeDistance(float3 worldPosition)
            {
                float3 p = CubeSpace(worldPosition);
                float spacing = 0.43;
                // The nearest cell of a finite 4 x 4 x 4 grid.
                float3 index = clamp(floor(p / spacing + 0.5), -2.0, 1.0);
                float3 cellCenter = index * spacing;
                float3 cell = p - cellCenter;
                float3 tileSize = float3(0.201, 0.201, 0.201);
                float tile = BoxDistance(cell, tileSize) - 0.007;

                // Recessed stripes on the outer faces of each tile.
                float3 a = abs(cell);
                float grooveX = BoxDistance(a - float3(0.205, 0.120, 0.0),
                                           float3(0.018, 0.008, 0.145));
                float grooveZ = BoxDistance(a - float3(0.0, 0.120, 0.205),
                                           float3(0.145, 0.008, 0.018));
                float distanceToCube = max(tile, -min(grooveX, grooveZ));

                distanceToCube = min(distanceToCube, BoxDistance(
                    p - float3(0.38, 0.78, -0.83), float3(0.09, 0.09, 0.09)));
                distanceToCube = min(distanceToCube, BoxDistance(
                    p - float3(0.47, 0.99, -0.76), float3(0.052, 0.052, 0.052)));
                distanceToCube = min(distanceToCube, BoxDistance(
                    p - float3(-0.94, 0.70, -0.55), float3(0.075, 0.075, 0.075)));
                distanceToCube = min(distanceToCube, BoxDistance(
                    p - float3(-1.13, 0.83, -0.59), float3(0.042, 0.042, 0.042)));
                return distanceToCube;
            }

            bool MarchCube(float3 origin, float3 direction, float limit, out float3 hit)
            {
                // Start at the entry of a sphere enclosing the cube and debris.
                float3 offset = origin - CubeCenter;
                float b = dot(offset, direction);
                float h = b * b - dot(offset, offset) + 1.95 * 1.95;
                hit = origin;
                if (h < 0.0)
                    return false;

                float root = sqrt(h);
                float t = max(0.0, -b - root);
                float end = min(limit, -b + root);

                [loop]
                for (int step = 0; step < 96 && t < end; ++step)
                {
                    hit = origin + direction * t;
                    float distanceToCube = CubeDistance(hit);
                    if (distanceToCube < HitEpsilon)
                        return true;

                    // Leave a margin for the cut-outs and repeated tiles.
                    t += distanceToCube * 0.75;
                }

                return false;
            }

            float3 CubeNormal(float3 p)
            {
                float e = 0.002;
                float3 dx = float3(e, 0, 0);
                float3 dy = float3(0, e, 0);
                float3 dz = float3(0, 0, e);
                return normalize(float3(
                    CubeDistance(p + dx) - CubeDistance(p - dx),
                    CubeDistance(p + dy) - CubeDistance(p - dy),
                    CubeDistance(p + dz) - CubeDistance(p - dz)));
            }

            float Hash(float2 p)
            {
                return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
            }

            float Noise(float2 p)
            {
                float2 cell = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(
                    lerp(Hash(cell), Hash(cell + float2(1, 0)), f.x),
                    lerp(Hash(cell + float2(0, 1)), Hash(cell + float2(1, 1)), f.x),
                    f.y);
            }

            float3 Sky(float3 direction)
            {
                float height = saturate(direction.y);
                float towardSun = saturate(dot(direction, SunDirection));
                float3 horizon = lerp(float3(0.59, 0.69, 0.78),
                                      float3(1.0, 0.70, 0.38), pow(towardSun, 3.0));
                float3 sky = lerp(horizon, float3(0.10, 0.22, 0.42), sqrt(height));

                float2 cloudUV = direction.xz * (2.0 / max(height + 0.16, 0.16));
                float cloudNoise = 0.66 * Noise(cloudUV)
                                 + 0.23 * Noise(cloudUV * 2.7)
                                 + 0.11 * Noise(cloudUV * 6.1);
                float cloud = smoothstep(0.51, 0.72, cloudNoise)
                            * smoothstep(0.005, 0.10, height);
                float3 cloudColor = lerp(float3(0.78, 0.84, 0.92),
                                         float3(1.0, 0.88, 0.69), towardSun);
                return lerp(sky, cloudColor, cloud * 0.85)
                     + float3(1.0, 0.72, 0.36) * pow(towardSun, 150.0);
            }

            float3 ShadeCube(float3 p, float3 direction)
            {
                float3 normal = CubeNormal(p);
                float facing = saturate(dot(normal, -direction));
                float3 local = CubeSpace(p);
                float phase = 8.0 * (1.0 - facing) + dot(local, float3(1.2, 2.2, 1.5));
                float3 film = 0.55 + 0.35 * cos(phase + float3(0.0, 2.094, 4.189));
                float3 metal = lerp(float3(0.68, 0.72, 0.78), film, _Iridescence);
                float3 reflectedSky = Sky(reflect(direction, normal));
                float directLight = 0.24 * saturate(dot(normal, SunDirection));
                return metal * (0.26 + directLight + reflectedSky * 0.73);
            }

            float3 WaterNormal(float2 p)
            {
                float time = _Time.y;
                float waveX = cos(dot(p, float2(8.0, 12.0)) + time * 1.5);
                float waveZ = cos(dot(p, float2(-12.0, 16.0)) - time * 1.1);
                float2 slope = _WaterRipple * float2(
                    0.027 * waveX - 0.021 * waveZ,
                    0.041 * waveX + 0.028 * waveZ);
                return normalize(float3(-slope.x, 1.0, -slope.y));
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float3 origin = _WorldSpaceCameraPos;
                float3 direction = normalize(input.positionWS - origin);
                float waterDistance = MaxDistance;
                if (direction.y < -0.0001)
                {
                    float t = (WaterHeight - origin.y) / direction.y;
                    if (t > 0.0)
                        waterDistance = min(t, MaxDistance);
                }

                float3 hit;
                if (MarchCube(origin, direction, waterDistance, hit))
                    return half4(ShadeCube(hit, direction), 1.0);

                if (waterDistance >= MaxDistance)
                    return half4(Sky(direction), 1.0);

                float3 water = origin + direction * waterDistance;
                float3 normal = WaterNormal(water.xz);
                float3 reflected = reflect(direction, normal);
                // Keep grazing reflections on the air side of the plane.
                if (reflected.y <= 0.0)
                    reflected = reflect(direction, float3(0, 1, 0));

                float3 reflectedHit;
                float3 reflectionColor;
                if (MarchCube(water + float3(0, 0.004, 0), reflected,
                              MaxDistance, reflectedHit))
                    reflectionColor = ShadeCube(reflectedHit, reflected);
                else
                    reflectionColor = Sky(reflected);

                float grazing = 1.0 - saturate(dot(normal, -direction));
                float fresnel = 0.52 + 0.48 * pow(grazing, 5.0);
                float3 color = lerp(float3(0.07, 0.19, 0.22), reflectionColor, fresnel);
                float haze = smoothstep(35.0, MaxDistance, waterDistance);
                return half4(lerp(color, Sky(direction), haze), 1.0);
            }
            ENDHLSL
        }
    }
}
