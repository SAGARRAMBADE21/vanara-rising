struct VrPart { float3 colour; float height; float3 bump; float rough; float shade; };

float2 VrRandom(float2 p) { return frac(sin(float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)))) * 43758.5453); }

// one scan laid on a plane; u and v are the directions of `at` in the world
void VrLay(inout VrPart sum, Texture2DArray Col, SamplerState ColS, Texture2DArray Nra, SamplerState NraS, float slice, float2 at, float2 dx, float2 dy, float3 u, float3 v, float size, float w)
{
    float2 turn = float2(1, -1) / size;                         // pictures count downwards
    float4 c = Col.SampleGrad(ColS, float3(at * turn, slice), dx * turn, dy * turn);
    float4 n = Nra.SampleGrad(NraS, float3(at * turn, slice), dx * turn, dy * turn);
    float2 t = n.xy * 2 - 1;
    sum.colour += w * c.rgb;
    sum.height += w * c.a;
    sum.bump += w * (t.x * u - t.y * v) / max(sqrt(saturate(1 - dot(t, t))), 0.3);
    sum.rough += w * n.z;
    sum.shade += w * n.w;
}

// rock in three sizes, each turned a little differently so that no repeat lines up: p close, q for boulders, r for whole walls
void VrRock(inout VrPart p, inout VrPart q, inout VrPart r, Texture2DArray Col, SamplerState ColS, Texture2DArray Nra, SamplerState NraS, float slice, float2 at, float2 dx, float2 dy, float3 u, float3 v, float size, float w)
{
    const float2x2 one = float2x2(0.86, -0.51, 0.51, 0.86), two = float2x2(0.94, 0.34, -0.34, 0.94);
    VrLay(p, Col, ColS, Nra, NraS, slice, at, dx, dy, u, v, size, w);
    VrLay(q, Col, ColS, Nra, NraS, slice, mul(one, at), mul(one, dx), mul(one, dy), 0.86 * u - 0.51 * v, 0.51 * u + 0.86 * v, size * 7.3, w);
    VrLay(r, Col, ColS, Nra, NraS, slice, mul(two, at), mul(two, dx), mul(two, dy), 0.94 * u + 0.34 * v, 0.94 * v - 0.34 * u, size * 41, w);
}

// one scan on flat ground, laid down three times with random shifts so that the repeat cannot be seen
void VrScatter(inout VrPart sum, Texture2DArray Col, SamplerState ColS, Texture2DArray Nra, SamplerState NraS, float slice, float2 at, float2 dx, float2 dy, float size)
{
    float2 uv = at / size, grid = uv * 1.7;
    dx /= size; dy /= size;
    grid = float2(grid.x - 0.57735027 * grid.y, 1.15470054 * grid.y);
    float2 cell = floor(grid);
    float3 t = float3(frac(grid), 0);
    t.z = 1 - t.x - t.y;
    float s = step(0, -t.z), r = 2 * s - 1;
    float3 w = float3(-t.z * r, s - t.y * r, s - t.x * r);
    float2 shift[3] = {VrRandom(cell + s), VrRandom(cell + float2(s, 1 - s)), VrRandom(cell + float2(1 - s, s))};
    float4 c[3];
    for (int i = 0; i < 3; i++)
    {
        c[i] = Col.SampleGrad(ColS, float3(uv + shift[i], slice), dx, dy);
        w[i] = pow(max(w[i], 0), 3) * (0.15 + c[i].a);
    }
    w /= w.x + w.y + w.z;
    for (int k = 0; k < 3; k++)
    {
        sum.colour += w[k] * c[k].rgb;
        sum.height += w[k] * c[k].a;
        [branch] if (w[k] > 0.03)
        {
            float4 n = Nra.SampleGrad(NraS, float3(uv + shift[k], slice), dx, dy);
            float2 b = n.xy * 2 - 1;
            sum.bump += w[k] * float3(b, 0) / max(sqrt(saturate(1 - dot(b, b))), 0.3);
            sum.rough += w[k] * n.z;
            sum.shade += w[k] * n.w;
        }
    }
}
