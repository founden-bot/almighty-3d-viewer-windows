// FBX, the binary kind every program writes: meshes where their models stand, colours, and textures stored inside the file.
#include <algorithm>
#include <cstring>
#include <map>
#include "read.h"

namespace {
template <class T> T get(const uint8_t* p) { T v; std::memcpy(&v, p, sizeof v); return v; }

struct Node { std::string_view name; std::vector<std::pair<char, const uint8_t*>> values; std::vector<Node> below;
  const Node* find(const char* n) const { for (auto& b : below) if (b.name == n) return &b; return nullptr; } };

struct Reader {
  const uint8_t* d; size_t n; bool wide; size_t seen = 0;
  bool node(size_t& at, size_t end, Node& out, bool& last, int depth) {
    size_t head = wide ? 25 : 13; last = false; if (depth > 32 || at > end || end - at < head || ++seen > 4000000) return false;
    uint64_t stop = wide ? get<uint64_t>(d + at) : get<uint32_t>(d + at), count = wide ? get<uint64_t>(d + at + 8) : get<uint32_t>(d + at + 4); size_t l = d[at + head - 1];
    if (!stop) { at += head; last = true; return true; }
    if (stop > end || stop < at + head + l) return false;
    out.name = {(const char*)d + at + head, l}; size_t p = at + head + l;
    for (uint64_t i = 0; i < count; i++) {
      if (p >= stop) return false;
      char t = (char)d[p++]; const uint8_t* v = d + p; size_t room = (size_t)stop - p, size;
      switch (t) {
        case 'Y': size = 2; break; case 'C': case 'B': size = 1; break; case 'I': case 'F': size = 4; break; case 'D': case 'L': size = 8; break;
        case 'S': case 'R': if (room < 4) return false; size = 4 + (size_t)get<uint32_t>(v); break;
        case 'f': case 'd': case 'l': case 'i': case 'b': if (room < 12) return false; size = 12 + (size_t)get<uint32_t>(v + 8); if (!get<uint32_t>(v + 4)) size = 12 + (size_t)get<uint32_t>(v) * (t == 'd' || t == 'l' ? 8 : t == 'b' ? 1 : 4); break;
        default: return false;
      }
      if (size > room) return false;
      if (out.values.size() < 16) out.values.emplace_back(t, v);
      p += size;
    }
    while (p < stop) { Node b; bool done; if (!node(p, (size_t)stop, b, done, depth + 1)) return false; if (done) break; out.below.push_back(std::move(b)); }
    at = (size_t)stop; return true;
  }
};
double number(const std::pair<char, const uint8_t*>& v) { switch (v.first) { case 'Y': return get<int16_t>(v.second); case 'C': case 'B': return *v.second; case 'I': return get<int32_t>(v.second); case 'F': return get<float>(v.second); case 'D': return get<double>(v.second); case 'L': return (double)get<int64_t>(v.second); } return 0; }
std::string_view text(const std::pair<char, const uint8_t*>& v) { return v.first == 'S' || v.first == 'R' ? std::string_view((const char*)v.second + 4, get<uint32_t>(v.second)) : std::string_view(); }
// An array, as numbers of one kind. `most` bounds what a damaged file can ask for.
template <class T> std::vector<T> array(const Node* n) {
  std::vector<T> out; if (!n || n->values.empty()) return out;
  char t = n->values[0].first; const uint8_t* p = n->values[0].second; int wide = t == 'd' || t == 'l' ? 8 : t == 'f' || t == 'i' ? 4 : 0; if (!wide) return out;
  size_t count = get<uint32_t>(p), size = get<uint32_t>(p + 8); if (count > 120000000) return out;
  std::vector<uint8_t> raw; const uint8_t* q = p + 12; if (get<uint32_t>(p + 4)) { if (size < 6) return out; if (!inflate(q + 2, size - 2, raw, count * wide) || raw.size() < count * wide) return out; q = raw.data(); }
  out.resize(count); for (size_t i = 0; i < count; i++) out[i] = t == 'd' ? (T)get<double>(q + i * 8) : t == 'l' ? (T)get<int64_t>(q + i * 8) : t == 'f' ? (T)get<float>(q + i * 4) : (T)get<int32_t>(q + i * 4);
  return out;
}
const Node* property(const Node& n, const char* name) { const Node* p = n.find("Properties70"); if (p) for (auto& e : p->below) if (!e.values.empty() && text(e.values[0]) == name) return &e; return nullptr; }
V3 three(const Node& n, const char* name, V3 d) { const Node* p = property(n, name); return p && p->values.size() >= 7 ? V3{(float)number(p->values[4]), (float)number(p->values[5]), (float)number(p->values[6])} : d; }
double onenumber(const Node& n, const char* name, double d) { const Node* p = property(n, name); return p && p->values.size() >= 5 ? number(p->values[4]) : d; }

M4 moved(V3 t) { M4 m; m.m[12] = t.x; m.m[13] = t.y; m.m[14] = t.z; return m; }
M4 scaled(V3 s) { M4 m; m.m[0] = s.x; m.m[5] = s.y; m.m[10] = s.z; return m; }
M4 rotated(V3 r, int order) {
  auto turn = [](int axis, float deg) { M4 m; float a = deg * 0.017453292f, c = std::cos(a), s = std::sin(a); int i = (axis + 1) % 3, j = (axis + 2) % 3; m.m[i * 4 + i] = c; m.m[i * 4 + j] = s; m.m[j * 4 + i] = -s; m.m[j * 4 + j] = c; return m; };
  static const int all[6][3] = {{0, 1, 2}, {0, 2, 1}, {1, 2, 0}, {1, 0, 2}, {2, 0, 1}, {2, 1, 0}}; const int* o = all[order >= 0 && order < 6 ? order : 0]; float v[3] = {r.x, r.y, r.z};
  return turn(o[2], v[o[2]]) * turn(o[1], v[o[1]]) * turn(o[0], v[o[0]]);
}
M4 backwards(const M4& r) { M4 m; for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) m.m[i * 4 + j] = r.m[j * 4 + i]; return m; }  // of a rotation
}  // namespace

bool readFbx(const uint8_t* d, size_t n, Model& m) {
  if (n < 64) return false;
  uint32_t version = get<uint32_t>(d + 23); if (version < 7000 || version > 9000) return false;
  Reader r{d, n, version >= 7500}; std::vector<Node> top; size_t at = 27; while (at < n) { Node x; bool last; if (!r.node(at, n, x, last, 0)) break; if (last) break; top.push_back(std::move(x)); }
  const Node *objects = nullptr, *links = nullptr, *settings = nullptr; for (auto& t : top) { if (t.name == "Objects") objects = &t; if (t.name == "Connections") links = &t; if (t.name == "GlobalSettings") settings = &t; }
  if (!objects || !links) return false;
  std::map<int64_t, const Node*> by; for (auto& o : objects->below) if (!o.values.empty() && o.values[0].first == 'L') by[get<int64_t>(o.values[0].second)] = &o;
  struct Link { int64_t from; std::string_view as; }; std::map<int64_t, std::vector<Link>> under; std::map<int64_t, std::vector<int64_t>> over;
  for (auto& c : links->below) if (c.values.size() >= 3 && c.values[1].first == 'L' && c.values[2].first == 'L') { int64_t a = get<int64_t>(c.values[1].second), b = get<int64_t>(c.values[2].second); under[b].push_back({a, c.values.size() > 3 ? text(c.values[3]) : ""}); over[a].push_back(b); }

  // Where each model stands, with the pivots of 3ds Max and Maya.
  std::map<int64_t, M4> world; std::map<int64_t, bool> shown;
  auto local = [&](const Node& o) {
    int order = (int)onenumber(o, "RotationOrder", 0); M4 pre = rotated(three(o, "PreRotation", {}), 0), post = rotated(three(o, "PostRotation", {}), 0); V3 rp = three(o, "RotationPivot", {}), sp = three(o, "ScalingPivot", {});
    return moved(three(o, "Lcl Translation", {})) * moved(three(o, "RotationOffset", {})) * moved(rp) * pre * rotated(three(o, "Lcl Rotation", {}), order) * backwards(post) * moved(rp * -1) * moved(three(o, "ScalingOffset", {})) * moved(sp) * scaled(three(o, "Lcl Scaling", {1, 1, 1})) * moved(sp * -1);
  };
  auto stand = [&](auto&& self, int64_t id, int depth) -> M4 {
    auto w = world.find(id); if (w != world.end()) return w->second;
    M4 here; auto o = by.find(id); bool on = true;
    if (o != by.end() && depth < 512) { here = local(*o->second); on = onenumber(*o->second, "Visibility", 1) > 0; for (int64_t p : over[id]) { auto q = by.find(p); if (q != by.end() && q->second->name == "Model") { here = self(self, p, depth + 1) * here; on = on && shown[p]; break; } } }
    shown[id] = on; return world[id] = here;
  };
  std::map<int64_t, int> materials, textures;
  auto texture = [&](int64_t id) {
    auto t = textures.find(id); if (t != textures.end()) return t->second;
    int out = -1;
    for (auto& v : under[id]) { auto o = by.find(v.from); if (o == by.end() || o->second->name != "Video") continue; const Node* c = o->second->find("Content"); if (!c || c->values.empty()) continue; auto b = text(c->values[0]); Picture p; if (b.size() > 16 && decodeImage((const uint8_t*)b.data(), b.size(), p)) { m.textures.push_back(std::move(p)); out = (int)m.textures.size() - 1; break; } }
    return textures[id] = out;
  };
  auto material = [&](int64_t id) {
    auto f = materials.find(id); if (f != materials.end()) return f->second;
    Material o; const Node& x = *by[id]; V3 c = three(x, "DiffuseColor", three(x, "Diffuse", {0.8f, 0.8f, 0.8f})); double k = onenumber(x, "DiffuseFactor", 1); o.r = c.x * (float)k; o.g = c.y * (float)k; o.b = c.z * (float)k;
    double clear = onenumber(x, "TransparencyFactor", 0); V3 tc = three(x, "TransparentColor", {0, 0, 0}); float see = (float)(clear * std::max({tc.x, tc.y, tc.z})); if (see > 0.05f && see < 0.98f) { o.blend = true; o.a = 1 - see; }
    for (auto& l : under[id]) if ((l.as == "DiffuseColor" || l.as == "Maya|baseColor" || l.as == "Maya|TEX_color_map" || l.as.find("base_color_map") != std::string_view::npos) && by.count(l.from)) { int t = texture(l.from); if (t >= 0) { o.texture = t; o.r = o.g = o.b = 1; o.cutout = true; break; } }
    m.materials.push_back(o); return materials[id] = (int)m.materials.size() - 1;
  };

  for (auto& e : by) {
    if (e.second->name != "Model") continue;
    M4 w = stand(stand, e.first, 0); if (!shown[e.first]) continue;
    std::vector<int> mats; const Node* mesh = nullptr; for (auto& l : under[e.first]) { auto o = by.find(l.from); if (o == by.end()) continue; if (o->second->name == "Material") mats.push_back(material(l.from)); if (o->second->name == "Geometry" && o->second->find("Vertices")) mesh = o->second; }
    if (!mesh) continue;
    const Node& x = *e.second; w = w * moved(three(x, "GeometricTranslation", {})) * rotated(three(x, "GeometricRotation", {}), 0) * scaled(three(x, "GeometricScaling", {1, 1, 1}));
    auto v = array<float>(mesh->find("Vertices")); auto f = array<int32_t>(mesh->find("PolygonVertexIndex")); size_t count = v.size() / 3;
    struct Layer { std::vector<float> v; std::vector<int32_t> i; bool corner = true, indexed = false; }; Layer normals, uvs; std::vector<int32_t> which; bool per = false;
    auto layer = [&](const char* name, const char* values, const char* index, Layer& l) { const Node* k = mesh->find(name); if (!k) return; l.v = array<float>(k->find(values)); const Node *how = k->find("MappingInformationType"), *ref = k->find("ReferenceInformationType"); l.corner = how && !how->values.empty() && text(how->values[0]) == "ByPolygonVertex"; if (!l.corner && !(how && !how->values.empty() && text(how->values[0]).substr(0, 8) == "ByVertic")) l.v.clear(); l.indexed = ref && !ref->values.empty() && text(ref->values[0]) != "Direct"; if (l.indexed) l.i = array<int32_t>(k->find(index)); };
    layer("LayerElementNormal", "Normals", "NormalsIndex", normals); layer("LayerElementUV", "UV", "UVIndex", uvs);
    if (const Node* k = mesh->find("LayerElementMaterial")) { which = array<int32_t>(k->find("Materials")); const Node* how = k->find("MappingInformationType"); per = how && !how->values.empty() && text(how->values[0]) == "ByPolygon"; }
    auto from = [](const Layer& l, size_t corner, size_t vertex, int parts) -> long { size_t i = l.corner ? corner : vertex; if (l.indexed) { if (i >= l.i.size() || l.i[i] < 0) return -1; i = (size_t)l.i[i]; } return (i + 1) * parts <= l.v.size() ? (long)(i * parts) : -1; };
    float det = dot(V3{w.m[0], w.m[1], w.m[2]}, cross(V3{w.m[4], w.m[5], w.m[6]}, V3{w.m[8], w.m[9], w.m[10]})); size_t start = 0, polygon = 0;
    for (size_t i = 0; i < f.size(); i++) {
      if (f[i] >= 0) continue;
      for (size_t k = start + 2; k <= i; k++) {
        size_t c[3] = {start, k - 1, k}; if (det < 0) std::swap(c[1], c[2]);
        Triangle t; int which1 = which.empty() ? 0 : which[per ? std::min(polygon, which.size() - 1) : 0]; t.material = which1 >= 0 && (size_t)which1 < mats.size() ? mats[which1] : -1; bool ok = true, lit = true;
        for (int j = 0; j < 3; j++) {
          int32_t q = f[c[j]]; size_t p = (size_t)(q < 0 ? ~q : q); if (p >= count) { ok = false; break; }
          t.c[j].p = w.point({v[p * 3], v[p * 3 + 1], v[p * 3 + 2]}); if (!finite3(t.c[j].p)) ok = false;
          long a = from(normals, c[j], p, 3); if (a >= 0) t.c[j].n = unit(w.way({normals.v[a], normals.v[a + 1], normals.v[a + 2]})); if (a < 0 || !finite3(t.c[j].n) || dot(t.c[j].n, t.c[j].n) < 0.5f) lit = false;
          long b = from(uvs, c[j], p, 2); if (b >= 0 && std::fabs(uvs.v[b]) < 1e6f && std::fabs(uvs.v[b + 1]) < 1e6f) { t.c[j].u = uvs.v[b]; t.c[j].v = 1 - uvs.v[b + 1]; }
        }
        if (!ok) continue;
        if (!lit) { V3 flat = unit(cross(t.c[1].p - t.c[0].p, t.c[2].p - t.c[0].p)); for (auto& q : t.c) q.n = flat; }
        if (m.triangles.size() >= MOST_TRIANGLES) return false;
        m.triangles.push_back(t);
      }
      start = i + 1; polygon++;
    }
  }
  m.materials.push_back(Material{}); for (auto& t : m.triangles) if (t.material < 0) t.material = (int)m.materials.size() - 1;
  if (settings) m.zUp = onenumber(*settings, "UpAxis", 1) == 2;
  return !m.triangles.empty();
}
