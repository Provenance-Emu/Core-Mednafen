// Boots a generated NES program through the Mednafen driver API, as
// Provenance's bridge does, and checks video, audio and save states.
#include <mednafen/mednafen.h>
#include <mednafen/mednafen-driver.h>
#include <mednafen/state-driver.h>
#include <mednafen/MemoryStream.h>
#include <mednafen/NativeVFS.h>
#include <mednafen/vb/vb.h>
#include <mednafen/vb/vip.h>

#include <algorithm>
#include <climits>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <unistd.h>

using namespace Mednafen;

namespace Mednafen {
// The driver side of the API; Provenance's bridge implements these.
void MDFND_MidSync(EmulateSpecStruct *, const unsigned) {}
void MDFND_MediaSetNotification(uint32, uint32, uint32, uint32) {}
void MDFND_SetMovieStatus(StateStatusStruct *) noexcept {}
void MDFND_SetStateStatus(StateStatusStruct *) noexcept {}
void MDFND_OutputInfo(const char *s) noexcept { fputs(s, stderr); }
void MDFND_OutputNotice(MDFN_NoticeType, const char *s) noexcept { fprintf(stderr, "%s\n", s); }
bool MDFND_CheckNeedExit(void) { return false; }
void MDFND_NetplayText(const char *, bool) {}
void MDFND_NetplaySetHints(bool, bool, uint32) {}
}

static void fail(int code, const char *what) {
    fprintf(stderr, "smoke: %s\n", what);
    exit(code);
}

// iNES, mapper 0, one 16 KiB PRG bank and one 8 KiB CHR bank. The program
// waits for the PPU, sets the backdrop to colour $21 with rendering off and
// then counts in zero page forever.
static std::vector<uint8_t> nes_rom() {
    std::vector<uint8_t> rom(16 + 0x4000 + 0x2000, 0);
    const uint8_t header[] = {'N', 'E', 'S', 0x1A, 1, 1, 0, 0};
    memcpy(rom.data(), header, sizeof(header));
    const uint8_t program[] = {
        0x78, 0xD8, 0xA2, 0xFF, 0x9A,             // sei; cld; ldx #$ff; txs
        0xAD, 0x02, 0x20,                         // lda $2002
        0xAD, 0x02, 0x20, 0x10, 0xFB,             // wait: lda $2002; bpl wait
        0xAD, 0x02, 0x20, 0x10, 0xFB,             // wait: lda $2002; bpl wait
        0xA9, 0x3F, 0x8D, 0x06, 0x20,             // lda #$3f; sta $2006
        0xA9, 0x00, 0x8D, 0x06, 0x20,             // lda #$00; sta $2006
        0xA9, 0x21, 0x8D, 0x07, 0x20,             // lda #$21; sta $2007
        0xA9, 0x00, 0x8D, 0x06, 0x20, 0x8D, 0x06, 0x20, // vram address back to 0
        0x8D, 0x01, 0x20,                         // sta $2001: rendering off
        0xA9, 0x01, 0x8D, 0x15, 0x40,             // lda #$01; sta $4015: pulse 1 on
        0xA9, 0xBF, 0x8D, 0x00, 0x40,             // lda #$bf; sta $4000: 50% duty, constant volume 15
        0xA9, 0xFD, 0x8D, 0x02, 0x40,             // lda #$fd; sta $4002: period $0fd, about 440 Hz
        0xA9, 0x00, 0x8D, 0x03, 0x40,             // lda #$00; sta $4003
        0xE6, 0x00, 0x4C, 0x40, 0xC0,             // loop: inc $00; jmp loop
    };
    static_assert(sizeof(program) == 0x40 + 5, "the loop starts at $C040");
    memcpy(&rom[16], program, sizeof(program));
    const uint16_t vectors[] = {0xC000, 0xC000, 0xC000};  // NMI, reset, IRQ
    memcpy(&rom[16 + 0x3FFA], vectors, sizeof(vectors));
    return rom;
}

struct Frame {
    MDFN_Surface *surface;
    std::vector<int32> widths;
    int16 sound[0x10000];
    EmulateSpecStruct spec;
};

static void emulate(MDFNGI *game, Frame &frame) {
    std::fill(frame.widths.begin(), frame.widths.end(), 0);
    frame.widths[0] = ~0;
    frame.spec = EmulateSpecStruct();
    frame.spec.surface = frame.surface;
    frame.spec.LineWidths = frame.widths.data();
    frame.spec.SoundRate = 48000;
    frame.spec.SoundBuf = frame.sound;
    frame.spec.SoundBufMaxSize = sizeof(frame.sound) / sizeof(frame.sound[0]) / 2;
    frame.spec.SoundVolume = 1.0;
    frame.spec.soundmultiplier = 1.0;
    MDFNI_Emulate(&frame.spec);
}

static const MDFN_Rect &display_rect(const Frame &frame) {
    const MDFN_Rect &rect = frame.spec.DisplayRect;
    if (rect.w <= 0 || rect.h <= 0 || rect.x < 0 || rect.y < 0 ||
        rect.w > frame.surface->w - rect.x || rect.h > frame.surface->h - rect.y)
        fail(7, "the display rectangle is empty or outside the surface");
    return rect;
}

// The visible pixels of some frames. Audio is left out: the output resampler
// isn't part of a state, so samples after a load differ by a few. The surface
// is filled with a sentinel first, so a frame that draws nothing can't pass by
// leaving the previous frame's pixels in place.
static std::vector<int32> run_frames(MDFNGI *game, Frame &frame, int count) {
    static const uint32 sentinel = 0x5A5A5A5A;
    MDFN_Surface *surface = frame.surface;
    std::vector<int32> output;
    for (int i = 0; i < count; i++) {
        std::fill(surface->pixels, surface->pixels + surface->pitchinpix * surface->h, sentinel);
        emulate(game, frame);
        const MDFN_Rect &rect = display_rect(frame);
        for (int32 y = rect.y; y < rect.y + rect.h; y++) {
            const uint32 *row = surface->pixels + y * surface->pitchinpix + rect.x;
            if (std::count(row, row + rect.w, sentinel)) fail(15, "a frame left visible pixels undrawn");
            output.insert(output.end(), row, row + rect.w);
        }
    }
    return output;
}

static std::vector<uint8_t> save_state() {
    MemoryStream stream(65536);
    MDFNSS_SaveSM(&stream, true);
    return std::vector<uint8_t>(stream.map(), stream.map() + stream.size());
}

static std::vector<uint8_t> machine(const std::vector<uint8_t> &state) {
    static const char section[] = "CPU";
    const auto start = std::search(state.begin(), state.end(), section, section + sizeof(section));
    if (start == state.end()) fail(12, "the state has no CPU section");
    return std::vector<uint8_t>(start, state.end());
}

static void load_state(const std::vector<uint8_t> &state) {
    MemoryStream stream;
    stream.write(state.data(), state.size());
    stream.rewind();
    MDFNSS_LoadSM(&stream, true);
}

int main() {
    char directory[] = "/tmp/mednafen-smoke-XXXXXX";
    if (!mkdtemp(directory)) fail(1, "mkdtemp failed");
    const std::string path = std::string(directory) + "/smoke.nes";
    const std::vector<uint8_t> rom = nes_rom();
    FILE *file = fopen(path.c_str(), "wb");
    if (!file || fwrite(rom.data(), 1, rom.size(), file) != rom.size() || fclose(file)) fail(2, "writing the ROM failed");

    if (!MDFNI_Init()) fail(3, "MDFNI_Init failed");
    if (!MDFNI_InitFinalize(directory)) fail(4, "MDFNI_InitFinalize failed");
    NativeVFS vfs;
    MDFNGI *game = MDFNI_LoadGame(nullptr, &vfs, path.c_str());
    if (!game) fail(5, "MDFNI_LoadGame failed");
    if (strcmp(game->shortname, "nes")) fail(6, "the ROM was not detected as NES");

    uint8 pad[2] = {};
    game->SetInput(0, "gamepad", pad);
    MDFN_PixelFormat format(MDFN_COLORSPACE_RGB, 4, 0, 8, 16, 24);
    Frame frame;
    frame.surface = new MDFN_Surface(nullptr, game->fb_width, game->fb_height, game->fb_width, format);
    frame.widths.resize(game->fb_height);

    int32 sound = 0;
    int lowest = INT_MAX, highest = INT_MIN;
    for (int i = 0; i < 30; i++) {
        emulate(game, frame);
        sound += frame.spec.SoundBufSize;
        if (i < 20) continue;  // let the power-on transient settle
        for (int32 s = 0; s < frame.spec.SoundBufSize * 2; s++) {
            lowest = std::min<int>(lowest, frame.sound[s]);
            highest = std::max<int>(highest, frame.sound[s]);
        }
    }
    const MDFN_Rect rect = display_rect(frame);
    if (sound <= 0) fail(8, "no audio samples");
    const uint32 pixel = frame.surface->pixels[(rect.y + rect.h / 2) * frame.surface->pitchinpix + rect.x + rect.w / 2];
    if (highest < lowest || highest - lowest < 1000) fail(13, "the pulse tone is silent");
    // Palette entry $21 is light blue: blue brightest, red darkest.
    const int red = pixel & 0xFF, green = (pixel >> 8) & 0xFF, blue = (pixel >> 16) & 0xFF;
    if (!(blue > green && green > red && blue >= 0xC0)) fail(9, "the backdrop is not light blue");

    // A loaded state must replay exactly. The NES state starts with the input
    // and Game Genie sections, and loading leaves the unused Game Genie bytes
    // as 0xFF where a fresh boot has zeroes, so compare from the CPU section on.
    const std::vector<uint8_t> before = save_state();
    const std::vector<int32> played = run_frames(game, frame, 5);
    const std::vector<uint8_t> first = save_state();
    if (machine(first) == machine(before)) fail(10, "emulation did not change the machine");
    load_state(before);
    const std::vector<int32> replayed = run_frames(game, frame, 5);
    if (machine(save_state()) != machine(first)) fail(11, "a loaded state did not replay the same frames");
    if (replayed != played) fail(14, "a loaded state drew different frames");

    // Provenance's Virtual Boy options call into the engine's VIP directly.
    MDFN_IEN_VB::VIP_SetParallaxDisable(true);

    MDFNI_CloseGame();
    delete frame.surface;
    MDFNI_Kill();
    puts("smoke: ok");
    return 0;
}
