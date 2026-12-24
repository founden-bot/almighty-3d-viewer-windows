// What Windows asks for a file's picture: a COM class that takes the file as a stream and gives back a bitmap. The package
// registers it (store/AppxManifest.xml); Windows runs it in a process of its own, never inside File Explorer.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <objbase.h>
#include <propsys.h>
#include <thumbcache.h>
#include <wincodec.h>
#include <algorithm>
#include <atomic>
#include <new>
#include <vector>
#include "picture.h"

// {8E0C5D7A-6B1F-4C39-9A52-3D41F7B0A16E}
static const CLSID CLSID_ModelPicture = {0x8e0c5d7a, 0x6b1f, 0x4c39, {0x9a, 0x52, 0x3d, 0x41, 0xf7, 0xb0, 0xa1, 0x6e}};
static std::atomic<long> alive{0};
constexpr ULONGLONG LARGEST = 768ull << 20;

template <class T> struct Held {
  T* p = nullptr; ~Held() { if (p) p->Release(); }
  T** operator&() { return &p; } T* operator->() const { return p; } operator T*() const { return p; }
};

bool decodeImage(const uint8_t* data, size_t size, Picture& out) {
  if (size > 0x7fffffff) return false;
  Held<IWICImagingFactory> factory; Held<IWICStream> stream; Held<IWICBitmapDecoder> decoder; Held<IWICBitmapFrameDecode> frame; Held<IWICFormatConverter> plain; UINT w = 0, h = 0;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory)))) return false;
  if (FAILED(factory->CreateStream(&stream)) || FAILED(stream->InitializeFromMemory(const_cast<BYTE*>(data), (DWORD)size))) return false;
  if (FAILED(factory->CreateDecoderFromStream(stream, nullptr, WICDecodeMetadataCacheOnDemand, &decoder)) || FAILED(decoder->GetFrame(0, &frame))) return false;
  if (FAILED(frame->GetSize(&w, &h)) || !w || !h || w > 8192 || h > 8192) return false;
  if (FAILED(factory->CreateFormatConverter(&plain)) || FAILED(plain->Initialize(frame, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0, WICBitmapPaletteTypeCustom))) return false;
  out.width = (int)w; out.height = (int)h; out.rgba.resize((size_t)w * h * 4);
  if (FAILED(plain->CopyPixels(nullptr, w * 4, (UINT)out.rgba.size(), out.rgba.data()))) { out = Picture{}; return false; }
  return true;
}

class ModelPicture final : public IInitializeWithStream, public IThumbnailProvider {
  std::atomic<long> holders{1}; IStream* file = nullptr;
  ~ModelPicture() { if (file) file->Release(); alive--; }
 public:
  ModelPicture() { alive++; }
  IFACEMETHODIMP QueryInterface(REFIID id, void** out) override {
    if (!out) return E_POINTER;
    if (id == IID_IUnknown || id == IID_IInitializeWithStream) *out = static_cast<IInitializeWithStream*>(this);
    else if (id == IID_IThumbnailProvider) *out = static_cast<IThumbnailProvider*>(this);
    else { *out = nullptr; return E_NOINTERFACE; }
    AddRef(); return S_OK;
  }
  IFACEMETHODIMP_(ULONG) AddRef() override { return (ULONG)++holders; }
  IFACEMETHODIMP_(ULONG) Release() override { long n = --holders; if (!n) delete this; return (ULONG)n; }
  IFACEMETHODIMP Initialize(IStream* stream, DWORD) override {
    if (file) return HRESULT_FROM_WIN32(ERROR_ALREADY_INITIALIZED);
    if (!stream) return E_POINTER;
    file = stream; file->AddRef(); return S_OK;
  }
  IFACEMETHODIMP GetThumbnail(UINT side, HBITMAP* bitmap, WTS_ALPHATYPE* alpha) override {
    if (!bitmap || !alpha) return E_POINTER;
    *bitmap = nullptr; *alpha = WTSAT_UNKNOWN;
    if (!file) return E_UNEXPECTED;
    try {
      STATSTG about{}; if (FAILED(file->Stat(&about, STATFLAG_NONAME)) || about.cbSize.QuadPart > LARGEST || about.cbSize.QuadPart < 16) return E_FAIL;
      std::vector<uint8_t> bytes((size_t)about.cbSize.QuadPart); size_t have = 0;
      while (have < bytes.size()) { ULONG got = 0; HRESULT r = file->Read(bytes.data() + have, (ULONG)std::min<size_t>(bytes.size() - have, 16u << 20), &got); if (FAILED(r)) return r; if (!got) break; have += got; }
      Picture p; if (!drawModel(bytes.data(), have, (int)std::min(1024u, std::max(32u, side)), p)) return E_FAIL;
      BITMAPINFO info{}; info.bmiHeader = {sizeof(BITMAPINFOHEADER), p.width, -p.height, 1, 32, BI_RGB, 0, 0, 0, 0, 0}; void* at = nullptr;
      HBITMAP made = CreateDIBSection(nullptr, &info, DIB_RGB_COLORS, &at, nullptr, 0); if (!made) return E_OUTOFMEMORY;
      auto* o = static_cast<uint8_t*>(at); const uint8_t* s = p.rgba.data();
      for (size_t i = 0; i < p.rgba.size(); i += 4) { unsigned a = s[i + 3]; o[i] = (uint8_t)((s[i + 2] * a + 127) / 255); o[i + 1] = (uint8_t)((s[i + 1] * a + 127) / 255); o[i + 2] = (uint8_t)((s[i] * a + 127) / 255); o[i + 3] = (uint8_t)a; }
      *bitmap = made; *alpha = WTSAT_ARGB; return S_OK;
    } catch (const std::bad_alloc&) { return E_OUTOFMEMORY; } catch (...) { return E_FAIL; }
  }
};

class Maker final : public IClassFactory {
 public:
  IFACEMETHODIMP QueryInterface(REFIID id, void** out) override { if (!out) return E_POINTER; if (id == IID_IUnknown || id == IID_IClassFactory) { *out = static_cast<IClassFactory*>(this); return S_OK; } *out = nullptr; return E_NOINTERFACE; }
  IFACEMETHODIMP_(ULONG) AddRef() override { return 2; }  // lives as long as the library
  IFACEMETHODIMP_(ULONG) Release() override { return 1; }
  IFACEMETHODIMP CreateInstance(IUnknown* outer, REFIID id, void** out) override {
    if (!out) return E_POINTER; *out = nullptr; if (outer) return CLASS_E_NOAGGREGATION;
    auto* one = new (std::nothrow) ModelPicture(); if (!one) return E_OUTOFMEMORY;
    HRESULT r = one->QueryInterface(id, out); one->Release(); return r;
  }
  IFACEMETHODIMP LockServer(BOOL on) override { alive += on ? 1 : -1; return S_OK; }
};

STDAPI DllGetClassObject(REFCLSID id, REFIID as, void** out) { static Maker maker; if (!out) return E_POINTER; *out = nullptr; return id == CLSID_ModelPicture ? maker.QueryInterface(as, out) : CLASS_E_CLASSNOTAVAILABLE; }
STDAPI DllCanUnloadNow() { return alive > 0 ? S_FALSE : S_OK; }
BOOL APIENTRY DllMain(HMODULE library, DWORD why, void*) { if (why == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(library); return TRUE; }
