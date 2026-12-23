// painting on the gpu needs ios 11 (textures over an IOSurface). on ios 10 every tile is painted by the cpu, so the calls end here

class SkImage;
class SkCanvas;
typedef struct { int state; unsigned long long tiles, fallbacks, surface_bytes; } yozora_metal_info;
extern "C" void yozora_metal_set_allowed(int) { }
extern "C" void yozora_metal_trim(void) { }
extern "C" void yozora_metal_info_read(yozora_metal_info *info) { if (info) *info = { }; }
// stands for sk_sp<SkImage>, which is handed back in a register like the pointer in it (SK_TRIVIAL_ABI)
SkImage *yozora_metal_tile(int, int, unsigned long, SkImage *, void *, void (*)(SkCanvas &, SkImage *, void *), void *, void **, bool *, bool *) { return nullptr; }
