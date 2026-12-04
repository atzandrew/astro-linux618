// d3d11-tri: smallest useful D3D11 check for DXVK on PanVK. No BC textures.
//
// Opens a 640x360 window, draws a coloured triangle over a blue clear for
// FRAMES frames (default 300) with present interval 0, then reads back the
// back buffer and checks three pixels:
//   corner (clear colour), centre (triangle, mostly green), and a point
//   left of the triangle (clear colour).
// Prints adapter name, frame rate and PASS/FAIL, exits 0 on PASS.
// Shaders are compiled at run time with D3DCompile (Wine's d3dcompiler_47).
//
// Build: x86_64-w64-mingw32-g++ -O2 -static -o d3d11-tri.exe d3d11-tri.cpp \
//            -ld3d11 -ldxgi -ld3dcompiler -luser32 -lgdi32
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <dxgi.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>

static const char *kShader = R"(
struct VSOut { float4 pos : SV_Position; float4 col : COLOR; };
VSOut vs(uint id : SV_VertexID) {
    float2 p[3] = { float2(0.0, 0.6), float2(0.6, -0.6), float2(-0.6, -0.6) };
    float4 c[3] = { float4(0.2, 1, 0.2, 1), float4(0.2, 1, 0.2, 1), float4(0.2, 1, 0.2, 1) };
    VSOut o; o.pos = float4(p[id], 0, 1); o.col = c[id]; return o;
}
float4 ps(VSOut i) : SV_Target { return i.col; }
)";

static LRESULT CALLBACK wndproc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcA(h, m, w, l);
}

#define CHECK(x) do { HRESULT hr_ = (x); if (FAILED(hr_)) { \
    printf("FAIL: %s = 0x%08lx\n", #x, (unsigned long)hr_); fflush(stdout); return 2; } } while (0)

int main(int argc, char **argv) {
    const int W = 640, H = 360;
    int frames = argc > 1 ? atoi(argv[1]) : 300;
    setvbuf(stdout, nullptr, _IONBF, 0);

    WNDCLASSA wc = {}; wc.lpfnWndProc = wndproc; wc.hInstance = GetModuleHandleA(nullptr);
    wc.lpszClassName = "d3d11tri"; RegisterClassA(&wc);
    RECT r = {0, 0, W, H}; AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    HWND hwnd = CreateWindowA("d3d11tri", "d3d11-tri", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                              CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left, r.bottom - r.top,
                              nullptr, nullptr, wc.hInstance, nullptr);

    DXGI_SWAP_CHAIN_DESC sd = {};
    sd.BufferCount = 2; sd.BufferDesc.Width = W; sd.BufferDesc.Height = H;
    sd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT; sd.OutputWindow = hwnd;
    sd.SampleDesc.Count = 1; sd.Windowed = TRUE; sd.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;

    ID3D11Device *dev; ID3D11DeviceContext *ctx; IDXGISwapChain *sc; D3D_FEATURE_LEVEL fl;
    CHECK(D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, nullptr, 0,
                                        D3D11_SDK_VERSION, &sd, &sc, &dev, &fl, &ctx));
    IDXGIDevice *xdev; IDXGIAdapter *ad; DXGI_ADAPTER_DESC ad_desc;
    dev->QueryInterface(__uuidof(IDXGIDevice), (void **)&xdev);
    xdev->GetAdapter(&ad); ad->GetDesc(&ad_desc);
    printf("adapter: %ls, feature level %x\n", ad_desc.Description, (unsigned)fl);

    ID3DBlob *vsb, *psb, *err = nullptr;
    if (FAILED(D3DCompile(kShader, strlen(kShader), "tri", nullptr, nullptr, "vs", "vs_5_0", 0, 0, &vsb, &err)) ||
        FAILED(D3DCompile(kShader, strlen(kShader), "tri", nullptr, nullptr, "ps", "ps_5_0", 0, 0, &psb, &err))) {
        printf("FAIL: shader compile: %s\n", err ? (char *)err->GetBufferPointer() : "?");
        return 2;
    }
    ID3D11VertexShader *vs; ID3D11PixelShader *ps;
    CHECK(dev->CreateVertexShader(vsb->GetBufferPointer(), vsb->GetBufferSize(), nullptr, &vs));
    CHECK(dev->CreatePixelShader(psb->GetBufferPointer(), psb->GetBufferSize(), nullptr, &ps));

    ID3D11Texture2D *bb; ID3D11RenderTargetView *rtv;
    CHECK(sc->GetBuffer(0, __uuidof(ID3D11Texture2D), (void **)&bb));
    CHECK(dev->CreateRenderTargetView(bb, nullptr, &rtv));
    D3D11_VIEWPORT vp = {0, 0, (float)W, (float)H, 0, 1};
    const float clear[4] = {0.1f, 0.2f, 0.8f, 1.0f};

    LARGE_INTEGER f, t0, t1; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&t0);
    for (int i = 0; i < frames; i++) {
        MSG msg; while (PeekMessageA(&msg, nullptr, 0, 0, PM_REMOVE)) DispatchMessageA(&msg);
        ctx->OMSetRenderTargets(1, &rtv, nullptr);
        ctx->RSSetViewports(1, &vp);
        ctx->ClearRenderTargetView(rtv, clear);
        ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ctx->VSSetShader(vs, nullptr, 0); ctx->PSSetShader(ps, nullptr, 0);
        ctx->Draw(3, 0);
        if (i == frames - 1) break;  // read the last frame back before presenting
        CHECK(sc->Present(0, 0));
    }
    QueryPerformanceCounter(&t1);
    double secs = double(t1.QuadPart - t0.QuadPart) / f.QuadPart;
    printf("frames: %d in %.2f s = %.1f fps\n", frames, secs, frames / secs);

    D3D11_TEXTURE2D_DESC td; bb->GetDesc(&td);
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    td.MiscFlags = 0;
    ID3D11Texture2D *st; CHECK(dev->CreateTexture2D(&td, nullptr, &st));
    ctx->CopyResource(st, bb);
    D3D11_MAPPED_SUBRESOURCE m; CHECK(ctx->Map(st, 0, D3D11_MAP_READ, 0, &m));
    auto px = [&](int x, int y) { return ((unsigned *)((char *)m.pData + y * m.RowPitch))[x]; };
    // R8G8B8A8: byte order R,G,B,A -> little-endian uint 0xAABBGGRR
    unsigned corner = px(5, 5), centre = px(W / 2, H / 2), left = px(W / 10, H / 2);
    ctx->Unmap(st, 0);
    auto is_clear = [](unsigned p) { return (p & 0xff) < 0x30 && ((p >> 8) & 0xff) > 0x28 &&
                                            ((p >> 8) & 0xff) < 0x40 && ((p >> 16) & 0xff) > 0xc0; };
    auto is_green = [](unsigned p) { return ((p >> 8) & 0xff) > 0xf0 && (p & 0xff) < 0x40 &&
                                            ((p >> 16) & 0xff) < 0x40; };
    bool ok = is_clear(corner) && is_green(centre) && is_clear(left);
    printf("pixels: corner %08x centre %08x left %08x\n", corner, centre, left);
    printf("%s\n", ok ? "PASS" : "FAIL: wrong pixels");
    return ok ? 0 : 1;
}
