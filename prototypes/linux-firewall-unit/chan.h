// Channel: two one-way rings in shared memory, bridged to an ordinary Linux network interface (TUN).
// The neighbour is untrusted: every index and length is copied once, then checked.
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <poll.h>
#include <sys/mman.h>
#include <sys/ioctl.h>
#include <net/if.h>
#include <linux/if_tun.h>
#define SLOTS 64
#define MTU 1500
struct slot { uint32_t len; uint8_t data[2044]; };
struct ring { volatile uint32_t head; uint8_t p0[60]; volatile uint32_t tail; uint8_t p1[60]; struct slot s[SLOTS]; };
static void channel(uint64_t phys, int side, const char *name) {
  int m = open("/dev/mem", O_RDWR | O_SYNC), t = open("/dev/net/tun", O_RDWR | O_NONBLOCK);
  struct ring *r = mmap(0, 2 * sizeof *r, PROT_READ | PROT_WRITE, MAP_SHARED, m, phys);
  struct ifreq q = {0}; strncpy(q.ifr_name, name, IFNAMSIZ - 1); q.ifr_flags = IFF_TUN | IFF_NO_PI;
  if (r == MAP_FAILED || ioctl(t, TUNSETIFF, &q)) _exit(1);
  struct ring *tx = &r[side], *rx = &r[!side]; uint32_t head = 0, tail = 0; uint8_t b[MTU];
  for (;;) {
    int idle = 1;
    if (head - tx->tail < SLOTS) { ssize_t n = read(t, b, MTU); if (n > 0) { struct slot *s = &tx->s[head % SLOTS];
      memcpy(s->data, b, n); s->len = n; __sync_synchronize(); tx->head = ++head; idle = 0; } }
    if (rx->head != tail) { __sync_synchronize(); struct slot *s = &rx->s[tail % SLOTS]; uint32_t n = *(volatile uint32_t *)&s->len;
      if (n && n <= MTU) { memcpy(b, s->data, n); write(t, b, n); } rx->tail = ++tail; idle = 0; }
    if (idle) usleep(200);
  }
}
