// The drawing: straight-on projection, one z-buffer, four samples a point, two lights and the sky.
#include <algorithm>
#include <cstring>
#include "read.h"

namespace {
struct Light { V3 to; float r, g, b; };

struct Texel { float r, g, b, a; };
Texel sample(const Pixels& t, float u, float v, const float* toLinear) {
  if (t.width <= 0 || t.height <= 0) return {1, 1, 1, 1};
  u -= std::floor(u); v -= std::floor(v);
  float x = u * t.width - 0.5f, y = v * t.height - 0.5f; int x0 = (int)std::floor(x), y0 = (int)std::floor(y); float fx = x - x0, fy = y - y0;
  Texel s{0, 0, 0, 0};
  for (int i = 0; i < 4; i++) {
    int xi = ((x0 + (i & 1)) % t.width + t.width) % t.width, yi = ((y0 + (i >> 1)) % t.height + t.height) % t.height;
    float w = ((i & 1) ? fx : 1 - fx) * ((i >> 1) ? fy : 1 - fy); const uint8_t* q = &t.rgba[((size_t)yi * t.width + xi) * 4];
    s.r += w * toLinear[q[0]]; s.g += w * toLinear[q[1]]; s.b += w * toLinear[q[2]]; s.a += w * q[3] / 255.f;
  }
  return s;
}

// Halved until its points are about as fine as the picture's, so a large texture does not turn to noise.
void shrink(Pixels& t, int to) {
  while (t.width > to * 2 && t.height > to * 2) {
    Pixels h; h.width = t.width / 2; h.height = t.height / 2; h.rgba.resize((size_t)h.width * h.height * 4);
    for (int y = 0; y < h.height; y++) for (int x = 0; x < h.width; x++) for (int k = 0; k < 4; k++) {
      const uint8_t* q = &t.rgba[((size_t)y * 2 * t.width + x * 2) * 4 + k]; size_t row = (size_t)t.width * 4;
      h.rgba[((size_t)y * h.width + x) * 4 + k] = (uint8_t)((q[0] + q[4] + q[row] + q[row + 4] + 2) / 4);
    }
    t = std::move(h);
  }
}

bool ownPicture(Pixels& own, int side, Pixels& out) {
  // The file's own picture, trimmed to what is on it, centred on a square.
  int x0 = own.width, y0 = own.height, x1 = -1, y1 = -1;
  for (int y = 0; y < own.height; y++) for (int x = 0; x < own.width; x++) if (own.rgba[((size_t)y * own.width + x) * 4 + 3] > 8) { x0 = std::min(x0, x); x1 = std::max(x1, x); y0 = std::min(y0, y); y1 = std::max(y1, y); }
  if (x1 < x0) return false;
  float w = (float)(x1 - x0 + 1), h = (float)(y1 - y0 + 1), scale = std::max(w, h) / side; float ox = x0 + w / 2 - scale * side / 2, oy = y0 + h / 2 - scale * side / 2;
  out.width = out.height = side; out.rgba.assign((size_t)side * side * 4, 0);
  int steps = std::max(1, std::min(8, (int)std::ceil(scale)));
  for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
    float sum[4] = {0, 0, 0, 0};
    for (int j = 0; j < steps; j++) for (int i = 0; i < steps; i++) {
      int sx = (int)std::floor(ox + (x + (i + 0.5f) / steps) * scale), sy = (int)std::floor(oy + (y + (j + 0.5f) / steps) * scale);
      if (sx < 0 || sy < 0 || sx >= own.width || sy >= own.height) continue;
      const uint8_t* q = &own.rgba[((size_t)sy * own.width + sx) * 4]; float a = q[3];
      sum[0] += q[0] * a; sum[1] += q[1] * a; sum[2] += q[2] * a; sum[3] += a;
    }
    uint8_t* o = &out.rgba[((size_t)y * side + x) * 4];
    if (sum[3] > 0) { for (int k = 0; k < 3; k++) o[k] = (uint8_t)std::min(255.f, sum[k] / sum[3] + 0.5f); o[3] = (uint8_t)std::min(255.f, sum[3] / (steps * steps) + 0.5f); }
  }
  return true;
}
}  // namespace

// Which format the bytes are in, by what they say themselves: Explorer hands over a stream without a name.
static bool readAny(const uint8_t* d, size_t n, Model& m) {
  if (n < 16) return false;
  const bool shapes = m.shapes;
  auto starts = [&](const char* s) { size_t l = std::strlen(s); return n >= l && !std::memcmp(d, s, l); };
  if (starts("glTF")) return readGlb(d, n, m);
  if (starts("Kaydara FBX Binary")) return readFbx(d, n, m);
  if (starts("GCDE")) return readGcode(d, n, m);
  if (starts("PK\x03\x04")) return read3mf(d, n, m);
  if (starts("BLENDER")) return readBlend(d, n, m);
  if (starts("ply\n") || starts("ply\r")) return readPly(d, n, m);
  if (starts("OFF") || starts("COFF") || starts("NOFF")) return readOff(d, n, m);
  if (readStl(d, n, m)) return true;
  m = Model{}; m.shapes = shapes;
  if (readGcode(d, n, m)) return true;
  m = Model{}; m.shapes = shapes;
  return readObj(d, n, m);
}

bool readModel(const uint8_t* d, size_t n, Model& m) {
  if (!readAny(d, n, m)) return false;
  if (m.materials.empty() && m.own.width <= 0) m.materials.push_back(Material{});
  // White clay on a white folder is no picture: a plain light material is drawn a little darker.
  for (auto& x : m.materials) if (x.texture < 0 && std::min({x.r, x.g, x.b}) > 0.45f) { x.r *= 0.55f; x.g *= 0.57f; x.b *= 0.6f; }
  return m.own.width > 0 || !m.triangles.empty();
}

bool drawModel(const uint8_t* data, size_t size, int side, Pixels& out) {
  if (side < 16 || side > 2048) return false;
  Model model;
  if (!readModel(data, size, model)) return false;
  if (model.own.width > 0) return ownPicture(model.own, side, out);
  if (model.triangles.empty()) return false;

  // Seen from the front, a little from the side and above: along `back`, with `up` up. A piece that lies flat is looked down on.
  auto turn = [&](V3 p) { return model.zUp ? V3{p.x, p.z, -p.y} : p; };
  V3 lo{1e30f, 1e30f, 1e30f}, hi{-1e30f, -1e30f, -1e30f};
  for (auto& t : model.triangles) for (auto& c : t.c) {
    c.p = turn(c.p); c.n = turn(c.n);
    lo = {std::min(lo.x, c.p.x), std::min(lo.y, c.p.y), std::min(lo.z, c.p.z)}; hi = {std::max(hi.x, c.p.x), std::max(hi.y, c.p.y), std::max(hi.z, c.p.z)};
  }
  V3 span = hi - lo, middle = (hi + lo) * 0.5f;
  if (!finite3(span) || std::max({span.x, span.y, span.z}) <= 0) return false;
  float flat = span.y / std::max({span.x, span.z, 1e-20f}), down = 0.32f + 0.62f * std::min(1.f, std::max(0.f, (0.35f - flat) / 0.25f)), side3 = 0.52f;
  V3 back = unit({std::sin(side3) * std::cos(down), std::sin(down), std::cos(side3) * std::cos(down)}), right = unit(cross({0, 1, 0}, back)), up = cross(back, right);

  float l = 1e30f, r = -1e30f, b = 1e30f, t = -1e30f;
  for (auto& tri : model.triangles) for (auto& c : tri.c) {
    V3 q = c.p - middle; c.p = {dot(q, right), dot(q, up), dot(q, back)}; c.n = {dot(c.n, right), dot(c.n, up), dot(c.n, back)};
    l = std::min(l, c.p.x); r = std::max(r, c.p.x); b = std::min(b, c.p.y); t = std::max(t, c.p.y);
  }
  const int S = 2, big = side * S; float room = big * 0.94f, scale = room / std::max({r - l, t - b, 1e-20f}), ox = big / 2.f - (l + r) / 2 * scale, oy = big / 2.f + (t + b) / 2 * scale;
  if (!std::isfinite(scale) || !std::isfinite(ox) || !std::isfinite(oy)) return false;

  float toLinear[256]; for (int i = 0; i < 256; i++) toLinear[i] = linear(i / 255.f);
  for (auto& x : model.textures) shrink(x, big);
  // In the camera's own space: from the upper left in front, from the right, and the light of the room above and below.
  const Light lights[2] = {{unit({-0.45f, 0.72f, 0.75f}), 1.02f, 1.0f, 0.97f}, {unit({0.85f, 0.1f, 0.45f}), 0.26f, 0.28f, 0.32f}};
  std::vector<float> depth((size_t)big * big, -1e30f), light((size_t)big * big * 4, 0.f);

  for (int pass = 0; pass < 2; pass++) for (auto& tri : model.triangles) {
    const Material& mat = model.materials[(size_t)tri.material < model.materials.size() ? tri.material : 0];
    if (mat.blend != (pass == 1)) continue;
    float px[3], py[3], pz[3];
    for (int i = 0; i < 3; i++) { px[i] = tri.c[i].p.x * scale + ox; py[i] = oy - tri.c[i].p.y * scale; pz[i] = tri.c[i].p.z; }
    float area = (px[1] - px[0]) * (py[2] - py[0]) - (px[2] - px[0]) * (py[1] - py[0]);
    if (!std::isfinite(area) || std::fabs(area) < 1e-9f) continue;
    bool behind = area > 0;  // the picture's y runs down, so a front face turns the other way
    if (behind && !mat.twoSided) continue;
    int x0 = std::max(0, (int)std::floor(std::min({px[0], px[1], px[2]}))), x1 = std::min(big - 1, (int)std::ceil(std::max({px[0], px[1], px[2]})));
    int y0 = std::max(0, (int)std::floor(std::min({py[0], py[1], py[2]}))), y1 = std::min(big - 1, (int)std::ceil(std::max({py[0], py[1], py[2]})));
    float inv = 1 / area; const Pixels* tex = mat.texture >= 0 && (size_t)mat.texture < model.textures.size() && model.textures[mat.texture].width > 0 ? &model.textures[mat.texture] : nullptr;
    for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
      float cx = x + 0.5f, cy = y + 0.5f;
      float w0 = ((px[1] - cx) * (py[2] - cy) - (px[2] - cx) * (py[1] - cy)) * inv, w1 = ((px[2] - cx) * (py[0] - cy) - (px[0] - cx) * (py[2] - cy)) * inv, w2 = 1 - w0 - w1;
      if (w0 < 0 || w1 < 0 || w2 < 0) continue;
      size_t at = (size_t)y * big + x; float z = w0 * pz[0] + w1 * pz[1] + w2 * pz[2];
      if (z <= depth[at]) continue;
      auto mix = [&](float a, float b2, float c) { return w0 * a + w1 * b2 + w2 * c; };
      float cr = mat.r, cg = mat.g, cb = mat.b, ca = mat.a;
      for (int k = 0; k < 4; k++) { float q = mix((float)(tri.c[0].colour >> (8 * k) & 255), (float)(tri.c[1].colour >> (8 * k) & 255), (float)(tri.c[2].colour >> (8 * k) & 255)) / 255; (k == 0 ? cr : k == 1 ? cg : k == 2 ? cb : ca) *= q; }
      if (tex) { Texel q = sample(*tex, mix(tri.c[0].u, tri.c[1].u, tri.c[2].u), mix(tri.c[0].v, tri.c[1].v, tri.c[2].v), toLinear); cr *= q.r; cg *= q.g; cb *= q.b; ca *= q.a; }
      if (mat.cutout && ca < 0.5f) continue;
      V3 n = unit(tri.c[0].n * w0 + tri.c[1].n * w1 + tri.c[2].n * w2); if (behind) n = n * -1;
      if (n.z < 0) n.z *= -0.4f;
      float sky = 0.5f + 0.5f * n.y, lr = 0.20f + 0.26f * sky, lg = 0.20f + 0.27f * sky, lb = 0.21f + 0.29f * sky;
      for (auto& li : lights) { float k = std::max(0.f, dot(n, li.to)); lr += li.r * k * 0.86f; lg += li.g * k * 0.86f; lb += li.b * k * 0.86f; }
      V3 half = unit(lights[0].to + V3{0, 0, 1}); float shine = 0.07f * std::pow(std::max(0.f, dot(n, half)), 28.f);
      float* o = &light[at * 4]; float a = mat.blend ? std::min(1.f, std::max(0.f, ca)) : 1.f;
      if (a <= 0.01f) continue;
      o[0] = o[0] * (1 - a) + (cr * lr + shine) * a; o[1] = o[1] * (1 - a) + (cg * lg + shine) * a; o[2] = o[2] * (1 - a) + (cb * lb + shine) * a; o[3] = o[3] * (1 - a) + a;
      if (!mat.blend) depth[at] = z;
    }
  }

  out.width = out.height = side; out.rgba.assign((size_t)side * side * 4, 0); size_t seen = 0;
  auto screen = [](float v) { v = std::max(0.f, v); v = v < 0.8f ? v : 0.8f + 0.2f * (1 - std::exp(-(v - 0.8f) / 0.2f)); return v <= 0.0031308f ? v * 12.92f : 1.055f * std::pow(v, 1 / 2.4f) - 0.055f; };
  for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
    float s[4] = {0, 0, 0, 0};
    for (int j = 0; j < S; j++) for (int i = 0; i < S; i++) { const float* q = &light[((size_t)(y * S + j) * big + x * S + i) * 4]; for (int k = 0; k < 4; k++) s[k] += q[k]; }
    if (s[3] <= 0) continue;
    seen++; uint8_t* o = &out.rgba[((size_t)y * side + x) * 4];
    for (int k = 0; k < 3; k++) o[k] = (uint8_t)(std::min(1.f, screen(s[k] / s[3])) * 255 + 0.5f);
    o[3] = (uint8_t)(std::min(1.f, s[3] / (S * S)) * 255 + 0.5f);
  }
  return seen > 4;
}
