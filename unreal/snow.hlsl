// Where snow lies. The land and the mountains around it use the same rule, so no border shows between them. P: place in metres, N: direction of the ground.
float2 VrRandom(float2 p) { return frac(sin(float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)))) * 43758.5453); }

float VrNoise(float2 p)                                         // smooth random patches, 0 to 1, one unit wide
{
    float2 i = floor(p), f = frac(p);
    f = f * f * (3 - 2 * f);
    return lerp(lerp(VrRandom(i).x, VrRandom(i + float2(1, 0)).x, f.x), lerp(VrRandom(i + float2(0, 1)).x, VrRandom(i + 1).x, f.x), f.y);
}

float VrCold(float3 P, float3 N)                                // 0 below the snow line, 1 where snow is everywhere; the line wanders up and down
{
    [branch] if (P.z < 480) return 0;
    float high = P.z + 110 * (VrNoise(P.xy / 210) * 2 - 1) + 50 * (VrNoise(P.xy / 47 + 9) * 2 - 1) - 50 * dot(N.xy, float2(0.79, 0.62));  // more on the shaded side
    return smoothstep(660, 880, high);
}

float VrSnow(float3 P, float3 N, float foot)                    // foot: size of one screen point on the ground, metres
{
    float deep = VrCold(P, N);
    [branch] if (deep <= 0) return 0;
    float grain = 0;                                            // crisp, frayed edges; only where they can be seen
    float size = 2.3, part = 0.13;
    for (int i = 0; i < 4; i++)
    {
        grain += part * saturate(1.6 - foot * 3 / size) * (VrNoise(P.xy / size + i * 7) * 2 - 1);
        size *= 0.33; part *= 0.72;
    }
    float lies = N.z + 0.14 * deep + 0.09 * (VrNoise(P.xy / 6.1 + 4) * 2 - 1);
    float soft = lerp(0.03, 0.12, saturate(foot / 2));
    return smoothstep(0.42 - soft, 0.42 + soft, deep * smoothstep(0.42, 0.68, lies) + grain);      // it slides off steep walls
}

float3 VrSnowBump(float2 at, float foot)                        // soft waves the wind makes; add to the direction of the ground
{
    float3 sum = 0;
    float size = 3.1, strength = 0.16;
    for (int i = 0; i < 3; i++)
    {
        float here = VrNoise(at / size);
        sum.xy += strength * saturate(1.5 - foot * 4 / size) * (here - float2(VrNoise((at + float2(0.35 * size, 0)) / size), VrNoise((at + float2(0, 0.35 * size)) / size)));
        size *= 0.31; strength *= 0.8;
    }
    return sum;
}
static const float3 VrSnowColour = float3(0.72, 0.79, 0.90);   // a little blue against the golden sun, else it looks like sand
