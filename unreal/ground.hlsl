// The land's surface. P: place in the world in metres, N: direction of the ground.
// Outputs: colour (returned), Bump (direction of the surface), Rest (roughness, shade).
float3 px = ddx(P), py = ddy(P);
float foot = max(length(px), length(py));                       // size of one screen point on the ground, metres
float2 map = (P.xy + 2032.5) / 4096, mx = px.xy / 4096, my = py.xy / 4096;
float2 rag = Col.SampleGrad(ColSampler, float3(P.xy / 7.3, 9), px.xy / 7.3, py.xy / 7.3).ga - float2(0.13, 0.5);
float2 ragged = map + rag * float2(6, 1.6) / 4096;              // borders follow stones and tufts, not the metre grid
float4 a = CoverA.SampleGrad(CoverASampler, ragged, mx, my);
float4 b = CoverB.SampleGrad(CoverBSampler, ragged, mx, my);
float4 c = CoverC.SampleGrad(CoverCSampler, ragged, mx, my);
float4 trace = Trace.SampleGrad(TraceSampler, map, mx, my);     // cracks, water streaks, wetness, broad variation

const float size[11] = {4.0, 4.6, 3.6, 15.0, 1.5, 2.0, 2.0, 2.0, 2.2, 15.0, 1.6};
float3 side = pow(abs(N), 6);
side /= side.x + side.y + side.z;
side = max(side - 0.12, 0);
side /= side.x + side.y + side.z;

VrPart sum = (VrPart)0;
float total = 0;
[loop] for (int i = 0; i < 11; i++)
{
    float w = i < 4 ? a[i] : i < 8 ? b[i - 4] : c[i - 8];
    [branch] if (w > 0.04)
    {
        VrPart p = (VrPart)0;
        if (i < 3)                                              // rock: laid on from the sides, in three sizes
        {
            VrPart q = (VrPart)0, r = (VrPart)0;
            [branch] if (side.x > 0) VrRock(p, q, r, Col, ColSampler, Nra, NraSampler, i, P.yz, px.yz, py.yz, float3(0, 1, 0), float3(0, 0, 1), size[i], side.x);
            [branch] if (side.y > 0) VrRock(p, q, r, Col, ColSampler, Nra, NraSampler, i, P.xz + 41, px.xz, py.xz, float3(1, 0, 0), float3(0, 0, 1), size[i], side.y);
            [branch] if (side.z > 0) VrRock(p, q, r, Col, ColSampler, Nra, NraSampler, i, P.xy + 23, px.xy, py.xy, float3(1, 0, 0), float3(0, 1, 0), size[i], side.z);
            float mean = i == 2 ? 0.16 : i == 1 ? 0.22 : 0.25;
            float2 grey = float2(dot(q.colour, float3(0.21, 0.72, 0.07)), dot(r.colour, float3(0.21, 0.72, 0.07))) / mean;
            p.colour *= lerp(1, clamp(grey.x, 0.3, 2.0), 0.6) * lerp(1, clamp(grey.y, 0.3, 2.0), 0.6);
            p.shade *= q.shade;
            p.bump += q.bump * 1.1 + r.bump * 0.8;
            p.height = p.height * 0.6 + q.height * 0.4;
        }
        else
            VrScatter(p, Col, ColSampler, Nra, NraSampler, i, P.xy, px.xy, py.xy, size[i]);
        float part = w * w * exp2(9 * p.height + 7 * w);        // the higher grain wins: hard, natural borders
        sum.colour += p.colour * part;
        sum.bump += p.bump * part;
        sum.rough += p.rough * part;
        sum.shade += p.shade * part;
        total += part;
    }
}
sum.colour /= total; sum.bump /= total; sum.rough /= total; sum.shade /= total;

float stone = saturate(a.x + a.y + 0.6 * a.z);
sum.colour *= lerp(0.72, 1.25, trace.x);
sum.colour *= lerp(1, float3(0.30, 0.31, 0.34), trace.y * stone * saturate(1.4 - N.z * 1.6));   // dark streaks where rain runs down
sum.colour *= lerp(float3(0.84, 0.92, 0.92), float3(1.16, 1.06, 0.94), trace.w);
sum.colour *= lerp(1, 0.55, trace.z);
float snow = VrSnow(P, N, foot);
sum.colour = lerp(sum.colour, VrSnowColour, snow);
Rest = lerp(float2(lerp(sum.rough, 0.32, trace.z * 0.9), sum.shade), float2(0.78, 1), snow);
sum.bump = lerp(sum.bump, VrSnowBump(P.xy, foot) + 0.25 * sum.bump, snow);
float3 g = sum.bump - N * dot(sum.bump, N);
Bump = normalize(N + g * saturate(1.3 - foot * 2));
return saturate(sum.colour);
