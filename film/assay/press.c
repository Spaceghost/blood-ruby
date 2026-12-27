// Final press pass on the Bloodshot RGB frame stream. A single paper
// negative stays put. Fine grain and occasional spots change every frame.
// The still and the first movie frame have the same exposure and seed.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

enum { W = 1920, H = 1080, pixels = W * H };
static unsigned char plate[pixels * 3];
static int16_t tooth[pixels];
static uint32_t state = 370617u;

static unsigned speck(void) {
    state ^= state << 13;
    state ^= state >> 17;
    state ^= state << 5;
    return state;
}

static int clamp(int n) { return n < 0 ? 0 : n > 255 ? 255 : n; }

int main(void) {
    // A pair of grain sizes and a sparse pitted mask. Ink loss has
    // irregular, feathered edges so it survives reduction in a feed.
    for (int y = 0; y < H; ++y) {
        for (int x = 0; x < W; ++x) {
            int k = y * W + x;
            int v = (int)(speck() & 127) - 64;
            if (x > 0) v += tooth[k - 1] / 3;
            if (y > 0) v += tooth[k - W] / 3;
            tooth[k] = v;
        }
    }
    for (int i = 0; i < 9200; ++i) {
        int x = 2 + speck() % (W - 4), y = 2 + speck() % (H - 4);
        int r = speck() % 9 == 0 ? 2 : 1;
        int density = 182 + (speck() % 771);
        for (int j = -r; j <= r; ++j)
            for (int k = -r; k <= r; ++k)
                tooth[(y + j) * W + (x + k)] -= density * r / (r + 3 * (j*j + k*k));
    }
    for (;;) {
        size_t n = fread(plate, 1, sizeof plate, stdin);
        if (n == 0 && feof(stdin)) break;
        if (n != sizeof plate) return 1;
        for (int i = 0; i < pixels; ++i) {
            int r = plate[3*i], g = plate[3*i+1], b = plate[3*i+2];
            uint32_t a = speck();
            int dust = (a >> 21) == 1 ? (int)((a >> 8) & 63) : 0;
            int stock = (int)(a & 63) + (int)((a >> 9) & 63) - 63;
            int ink = ((tooth[i] + stock) * r) >> 11;
            int black = (stock >> 4) + dust;
            plate[3*i]   = clamp(r + ink + black);
            plate[3*i+1] = clamp(g + (ink * (g+64) >> 8) + black);
            plate[3*i+2] = clamp(b + (ink * (b+56) >> 8) + black);
        }
        if (fwrite(plate, 1, n, stdout) != n) return 1;
    }
    return (fflush(stdout) != 0 || ferror(stdin)) ? 1 : 0;
}
