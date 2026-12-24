// GLB (and VRM, which is one): meshes, materials, base colour textures, skins in the pose the file rests in.
#include <algorithm>
#include <cstring>
#include "json.h"
#include "read.h"

namespace {
uint32_t u32(const uint8_t* p) { uint32_t v; std::memcpy(&v, p, 4); return v; }

struct Reader {
  const Json& g; const uint8_t* bin; size_t n; Model& m; std::vector<M4> world; std::vector<uint8_t> placed; bool turned = false; float cutoffScale = 1;

  struct View { const uint8_t* at = nullptr; size_t count = 0, stride = 0; int type = 0, parts = 0; bool unit = false; };
  bool view(int accessor, View& v) const {
    const Json& a = g["accessors"][(size_t)accessor]; if (accessor < 0 || !a || a["sparse"]) return false;
    const Json& b = g["bufferViews"][(size_t)a["bufferView"].at()]; if (a["bufferView"].at() < 0 || !b || b["extensions"]["EXT_meshopt_compression"] || b["extensions"]["KHR_meshopt_compression"] || b["buffer"].at() > 0) return false;
    v.type = a["componentType"].at(); const std::string& t = a["type"].text; v.parts = t == "SCALAR" ? 1 : t == "VEC2" ? 2 : t == "VEC3" ? 3 : t == "VEC4" ? 4 : t == "MAT4" ? 16 : 0;
    int wide = v.type == 5120 || v.type == 5121 ? 1 : v.type == 5122 || v.type == 5123 ? 2 : v.type == 5125 || v.type == 5126 ? 4 : 0; if (!wide || !v.parts || a["count"].at() <= 0) return false;
    v.count = (size_t)a["count"].at(); v.stride = b["byteStride"].at() > 0 ? (size_t)b["byteStride"].at() : (size_t)wide * v.parts; v.unit = a["normalized"].yes();
    double from = b["byteOffset"].or_(0) + a["byteOffset"].or_(0), length = (double)(v.count - 1) * (double)v.stride + wide * v.parts;
    if (from < 0 || from + length > (double)n || (a["byteOffset"].or_(0) + length > b["byteLength"].or_(0) + 0.5)) return false;
    v.at = bin + (size_t)from; return true;
  }
  static float one(const View& v, size_t i, int k) {
    const uint8_t* p = v.at + i * v.stride;
    switch (v.type) {
      case 5126: { float f; std::memcpy(&f, p + k * 4, 4); return f; }
      case 5125: return (float)u32(p + k * 4);
      case 5123: { uint16_t s; std::memcpy(&s, p + k * 2, 2); return v.unit ? s / 65535.f : s; }
      case 5122: { int16_t s; std::memcpy(&s, p + k * 2, 2); return v.unit ? std::max(-1.f, s / 32767.f) : s; }
      case 5121: return v.unit ? p[k] / 255.f : p[k];
      default: return v.unit ? std::max(-1.f, (int8_t)p[k] / 127.f) : (int8_t)p[k];
    }
  }
  static size_t index(const View& v, size_t i) { const uint8_t* p = v.at + i * v.stride; return v.type == 5125 ? u32(p) : v.type == 5123 ? (size_t)(p[0] | p[1] << 8) : *p; }

  M4 local(const Json& node) const {
    M4 r; const Json& x = node["matrix"];
    if (x.size() == 16) { for (size_t i = 0; i < 16; i++) r.m[i] = (float)x[i].or_(0); return r; }
    const Json &t = node["translation"], &q = node["rotation"], &s = node["scale"];
    float a = (float)q[0].or_(0), b = (float)q[1].or_(0), c = (float)q[2].or_(0), w = (float)q[3].or_(1), sx = (float)s[0].or_(1), sy = (float)s[1].or_(1), sz = (float)s[2].or_(1);
    r.m = {(1 - 2 * (b * b + c * c)) * sx, 2 * (a * b + c * w) * sx, 2 * (a * c - b * w) * sx, 0, 2 * (a * b - c * w) * sy, (1 - 2 * (a * a + c * c)) * sy, 2 * (b * c + a * w) * sy, 0, 2 * (a * c + b * w) * sz, 2 * (b * c - a * w) * sz, (1 - 2 * (a * a + b * b)) * sz, 0, (float)t[0].or_(0), (float)t[1].or_(0), (float)t[2].or_(0), 1};
    return r;
  }
  bool walk(int i, const M4& above, int depth) {
    const Json& node = g["nodes"][(size_t)i]; if (i < 0 || !node || depth > 256 || (size_t)i >= world.size()) return true;
    if (placed[i]) return false;
    placed[i] = 1; world[i] = above * local(node); const Json& below = node["children"];
    for (size_t k = 0; k < below.size(); k++) if (!walk(below[k].at(), world[i], depth + 1)) return false;
    return true;
  }
  // Which of the pictures a material shows, by its place among the file's images.
  int picture(const Json& info, std::vector<int>& known) {
    const Json& t = g["textures"][(size_t)info["index"].at()]; if (info["index"].at() < 0 || !t) return -1;
    int s = t["source"].at(); if (s < 0) s = t["extensions"]["EXT_texture_webp"]["source"].at();
    if (s < 0 || (size_t)s >= known.size()) return -1;
    if (known[s] != -2) return known[s];
    known[s] = -1; const Json& b = g["bufferViews"][(size_t)g["images"][(size_t)s]["bufferView"].at()]; double from = b["byteOffset"].or_(0), length = b["byteLength"].or_(0);
    Picture p; if (g["images"][(size_t)s]["bufferView"].at() < 0 || from < 0 || length <= 0 || from + length > (double)n || !decodeImage(bin + (size_t)from, (size_t)length, p)) return -1;
    m.textures.push_back(std::move(p)); return known[s] = (int)m.textures.size() - 1;
  }
  bool mesh(const Json& node, int at) {
    const Json& ps = g["meshes"][(size_t)node["mesh"].at()]["primitives"]; if (node["mesh"].at() < 0) return true;
    std::vector<M4> bones; const Json& skin = g["skins"][(size_t)node["skin"].at()];
    if (node["skin"].at() >= 0 && skin) {
      View inverse; bool has = view(skin["inverseBindMatrices"].at(), inverse) && inverse.parts == 16 && inverse.type == 5126; const Json& j = skin["joints"];
      for (size_t i = 0; i < j.size(); i++) { M4 b; if (has && i < inverse.count) for (int k = 0; k < 16; k++) b.m[k] = one(inverse, i, k); int joint = j[i].at(); bones.push_back((joint >= 0 && (size_t)joint < world.size() ? world[joint] : M4{}) * b); }
    }
    for (size_t p = 0; p < ps.size(); p++) {
      const Json& prim = ps[p]; const Json& a = prim["attributes"]; int mode = prim["mode"] ? prim["mode"].at() : 4; if (mode < 4 || mode > 6) continue;
      if (prim["extensions"]["KHR_draco_mesh_compression"]) return false;
      View pos, nor, uv, col, joints, weights, ix; if (!view(a["POSITION"].at(), pos) || pos.parts != 3) return false;
      int mat = prim["material"].at(); const Json& tex = g["materials"][(size_t)mat]["pbrMetallicRoughness"]["baseColorTexture"]; int set = tex["texCoord"].at() == 1 ? 1 : 0; const Json& move = tex["extensions"]["KHR_texture_transform"];
      bool hn = view(a["NORMAL"].at(), nor) && nor.parts == 3 && nor.count >= pos.count, hu = view(a[set ? "TEXCOORD_1" : "TEXCOORD_0"].at(), uv) && uv.parts == 2 && uv.count >= pos.count, hc = view(a["COLOR_0"].at(), col) && col.parts >= 3 && col.count >= pos.count;
      bool hs = !bones.empty() && view(a["JOINTS_0"].at(), joints) && view(a["WEIGHTS_0"].at(), weights) && joints.parts == 4 && weights.parts == 4 && joints.count >= pos.count && weights.count >= pos.count;
      bool hi = (bool)prim["indices"]; if (hi && (!view(prim["indices"].at(), ix) || ix.parts != 1)) return false;
      float ou = (float)move["offset"][0].or_(0), ov = (float)move["offset"][1].or_(0), su = (float)move["scale"][0].or_(1), sv = (float)move["scale"][1].or_(1);
      size_t count = hi ? ix.count : pos.count, faces = mode == 4 ? count / 3 : count > 2 ? count - 2 : 0; if (m.triangles.size() + faces > MOST_TRIANGLES) return false;
      auto corner = [&](size_t i, Corner& c) {
        V3 q{one(pos, i, 0), one(pos, i, 1), one(pos, i, 2)}, r = hn ? V3{one(nor, i, 0), one(nor, i, 1), one(nor, i, 2)} : V3{}; if (nor.unit || !hn) r = unit(r);
        if (hs) {
          V3 sum{}, way{}; float all = 0;
          for (int k = 0; k < 4; k++) { float w = one(weights, i, k); size_t b = (size_t)one(joints, i, k); if (w <= 0 || b >= bones.size()) continue; sum = sum + bones[b].point(q) * w; way = way + bones[b].way(r) * w; all += w; }
          c.p = all > 0 ? sum * (1 / all) : world[at].point(q); c.n = unit(way);
        } else { c.p = world[at].point(q); c.n = unit(world[at].way(r)); }
        if (turned) { c.p = {-c.p.x, c.p.y, -c.p.z}; c.n = {-c.n.x, c.n.y, -c.n.z}; }
        if (hu) { c.u = one(uv, i, 0) * su + ou; c.v = one(uv, i, 1) * sv + ov; if (!std::isfinite(c.u) || !std::isfinite(c.v) || std::fabs(c.u) > 1e6f || std::fabs(c.v) > 1e6f) c.u = c.v = 0; }
        if (hc) c.colour = pack(one(col, i, 0), one(col, i, 1), one(col, i, 2), col.parts > 3 ? one(col, i, 3) : 1);
      };
      for (size_t f = 0; f < faces; f++) {
        size_t t[3]; if (mode == 4) for (int k = 0; k < 3; k++) t[k] = f * 3 + k; else if (mode == 5) { t[0] = f; t[1] = f + 1 + (f & 1); t[2] = f + 2 - (f & 1); } else { t[0] = 0; t[1] = f + 1; t[2] = f + 2; }
        if (hi) for (auto& k : t) k = index(ix, k);
        if (std::max({t[0], t[1], t[2]}) >= pos.count) continue;
        Triangle out; out.material = mat >= 0 && (size_t)mat < m.materials.size() ? mat : (int)m.materials.size() - 1; for (int k = 0; k < 3; k++) corner(t[k], out.c[k]);
        if (!finite3(out.c[0].p) || !finite3(out.c[1].p) || !finite3(out.c[2].p)) continue;
        V3 flat = unit(cross(out.c[1].p - out.c[0].p, out.c[2].p - out.c[0].p)); for (auto& c : out.c) if (!hn || !finite3(c.n) || dot(c.n, c.n) < 0.5f) c.n = flat;
        m.triangles.push_back(out);
      }
    }
    return true;
  }
};
}  // namespace

bool readGlb(const uint8_t* d, size_t n, Model& m) {
  if (n < 28 || u32(d + 4) != 2) return false;
  size_t js = u32(d + 12); if (u32(d + 16) != 0x4e4f534a || js > n - 20) return false;
  size_t at = 20 + ((js + 3) & ~(size_t)3); const uint8_t* bin = d; size_t length = 0; if (at + 8 <= n && u32(d + at + 4) == 0x004e4942) { bin = d + at + 8; length = std::min((size_t)u32(d + at), n - at - 8); }
  Json g; if (!JsonReader((const char*)d + 20, js).value(g)) return false;
  Reader r{g, bin, length, m, {}, {}}; size_t nodes = g["nodes"].size(); r.world.resize(nodes); r.placed.assign(nodes, 0); r.turned = (bool)g["extensions"]["VRM"];  // a VRM 0 avatar looks the other way
  int scene = g["scene"].at(); const Json& roots = g["scenes"][(size_t)std::max(0, scene)]["nodes"];
  for (size_t i = 0; i < roots.size(); i++) if (!r.walk(roots[i].at(), M4{}, 0)) return false;
  if (!roots.size()) for (size_t i = 0; i < nodes; i++) if (!r.placed[i]) r.walk((int)i, M4{}, 0);
  std::vector<int> known(std::min(g["images"].size(), (size_t)4096), -2); const Json& mats = g["materials"];
  for (size_t i = 0; i < mats.size(); i++) {
    const Json& x = mats[i]; const Json& p = x["pbrMetallicRoughness"]; const Json& f = p["baseColorFactor"]; Material o;
    o.r = (float)f[0].or_(1); o.g = (float)f[1].or_(1); o.b = (float)f[2].or_(1); o.a = (float)f[3].or_(1); o.texture = r.picture(p["baseColorTexture"], known);
    // Older exporters keep the colour in the material model from before.
    const Json& old = x["extensions"]["KHR_materials_pbrSpecularGlossiness"]; if (old) { const Json& e = old["diffuseFactor"]; o.r = (float)e[0].or_(1); o.g = (float)e[1].or_(1); o.b = (float)e[2].or_(1); o.a = (float)e[3].or_(1); o.texture = r.picture(old["diffuseTexture"], known); }
    // Glass has little colour of its own.
    if (x["extensions"]["KHR_materials_transmission"]["transmissionFactor"].or_(0) > 0.5) { o.blend = true; o.a = std::min(o.a, 0.35f); }
    const std::string& how = x["alphaMode"].text; o.blend = o.blend || how == "BLEND"; o.cutout = how == "MASK"; o.twoSided = x["doubleSided"].yes() || o.blend; m.materials.push_back(o);
  }
  m.materials.push_back(Material{});
  for (size_t i = 0; i < nodes; i++) if (r.placed[i] && g["nodes"][i]["mesh"] && !r.mesh(g["nodes"][i], (int)i)) return false;
  return !m.triangles.empty();
}
