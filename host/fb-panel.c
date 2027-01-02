// SPDX-License-Identifier: GPL-3.0-only
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <linux/input.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <unistd.h>

#define IDFB 0x42464449u
#define IDPW 0x57504449u
#define IDCB 0x42434449u
#define IDTC 0x43544449u
#define IDCX 0x58434449u
#define IDCP 0x50434449u
#define IDTS 0x53544449u
#define IDSR 0x52534449u
#define IDKL 0x4c4b4449u
#define IDGE 0x45474449u
#define IDGC 0x43474449u
#define IDGV 0x56474449u
#define IDGL 0x4c474449u
#define MAX_FRAME_BYTES (64u * 1024u * 1024u)

struct framebuffer {
  int fd;
  uint8_t *memory;
  size_t length;
  struct fb_fix_screeninfo fix;
  struct fb_var_screeninfo var;
};

#define MAX_TOUCHES 16

struct touch_contact {
  int active;
  int dirty;
  int phase;
  int x;
  int y;
};

struct touch_input {
  int fd;
  int slot;
  int use_mt;
  struct input_absinfo xabs;
  struct input_absinfo yabs;
  struct touch_contact contacts[MAX_TOUCHES];
};

static uint32_t get32(const uint8_t *p) {
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void put32(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)v;
  p[1] = (uint8_t)(v >> 8);
  p[2] = (uint8_t)(v >> 16);
  p[3] = (uint8_t)(v >> 24);
}

static int read_full(int fd, void *buffer, size_t length) {
  uint8_t *p = buffer;
  while (length) {
    ssize_t n = recv(fd, p, length, 0);
    if (n == 0) return 0;
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    p += (size_t)n;
    length -= (size_t)n;
  }
  return 1;
}

static int write_full(int fd, const void *buffer, size_t length) {
  const uint8_t *p = buffer;
  while (length) {
    ssize_t n = send(fd, p, length, MSG_NOSIGNAL);
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    if (n == 0) return -1;
    p += (size_t)n;
    length -= (size_t)n;
  }
  return 0;
}
static int discard_full(int fd, size_t length) {
  uint8_t buffer[4096];
  while (length) {
    size_t chunk = length < sizeof(buffer) ? length : sizeof(buffer);
    int result = read_full(fd, buffer, chunk);
    if (result <= 0) return result;
    length -= chunk;
  }
  return 1;
}


static uint32_t channel(uint8_t value, struct fb_bitfield field) {
  if (!field.length) return 0;
  uint64_t max = (1ull << field.length) - 1ull;
  return (uint32_t)((((uint64_t)value * max + 127ull) / 255ull) << field.offset);
}

static int framebuffer_open(struct framebuffer *fb, const char *requested) {
  const char *paths[] = {requested, "/dev/graphics/fb0", "/dev/fb0", NULL};
  memset(fb, 0, sizeof(*fb));
  fb->fd = -1;

  for (int i = 0; paths[i]; ++i) {
    if (!paths[i] || !*paths[i]) continue;
    fb->fd = open(paths[i], O_RDWR | O_CLOEXEC);
    if (fb->fd >= 0) {
      fprintf(stderr, "[iDker-fb] framebuffer: %s\n", paths[i]);
      break;
    }
    if (requested && i == 0 && strcmp(requested, paths[1]) != 0 &&
        strcmp(requested, paths[2]) != 0) {
      fprintf(stderr, "[iDker-fb] cannot open %s: %s\n", requested, strerror(errno));
    }
  }
  if (fb->fd < 0) {
    fprintf(stderr, "[iDker-fb] no readable framebuffer device found\n");
    return -1;
  }
  if (ioctl(fb->fd, FBIOGET_FSCREENINFO, &fb->fix) < 0 ||
      ioctl(fb->fd, FBIOGET_VSCREENINFO, &fb->var) < 0) {
    fprintf(stderr, "[iDker-fb] framebuffer query failed: %s\n", strerror(errno));
    close(fb->fd);
    fb->fd = -1;
    return -1;
  }
  if ((fb->var.bits_per_pixel != 16 && fb->var.bits_per_pixel != 32) ||
      !fb->var.xres || !fb->var.yres || !fb->fix.line_length) {
    fprintf(stderr, "[iDker-fb] unsupported mode: %ux%u @ %u bpp\n",
            fb->var.xres, fb->var.yres, fb->var.bits_per_pixel);
    close(fb->fd);
    fb->fd = -1;
    return -1;
  }
  fb->length = fb->fix.smem_len;
  if (!fb->length) fb->length = (size_t)fb->fix.line_length * fb->var.yres_virtual;
  const uint64_t last_byte =
      (uint64_t)(fb->var.yoffset + fb->var.yres - 1u) * fb->fix.line_length +
      (uint64_t)(fb->var.xoffset + fb->var.xres) * (fb->var.bits_per_pixel / 8u);
  if (last_byte > fb->length) {
    fprintf(stderr, "[iDker-fb] framebuffer mode exceeds mapped memory (%llu > %zu)\n",
            (unsigned long long)last_byte, fb->length);
    close(fb->fd);
    fb->fd = -1;
    return -1;
  }
  fb->memory = mmap(NULL, fb->length, PROT_READ | PROT_WRITE, MAP_SHARED, fb->fd, 0);
  if (fb->memory == MAP_FAILED) {
    fprintf(stderr, "[iDker-fb] framebuffer mmap failed: %s\n", strerror(errno));
    fb->memory = NULL;
    close(fb->fd);
    fb->fd = -1;
    return -1;
  }
  fprintf(stderr, "[iDker-fb] mode %ux%u (%u bpp, stride %u)\n",
          fb->var.xres, fb->var.yres, fb->var.bits_per_pixel, fb->fix.line_length);
  return 0;
}

static void framebuffer_close(struct framebuffer *fb) {
  if (fb->memory) munmap(fb->memory, fb->length);
  if (fb->fd >= 0) close(fb->fd);
}

static void render(struct framebuffer *fb, uint32_t width, uint32_t height,
                   const uint8_t *rgba) {
  const uint32_t bpp = fb->var.bits_per_pixel / 8;
  const uint32_t xres = fb->var.xres;
  const uint32_t yres = fb->var.yres;
  const uint32_t xoff = fb->var.xoffset;
  const uint32_t yoff = fb->var.yoffset;

  /*
   * Common 32-bit RGBA fbdev mode: avoid a per-pixel bitfield conversion
   * when the panel geometry and memory layout already match HostLink.
   */
  if (bpp == 4 && width == xres && height == yres && !xoff && !yoff &&
      fb->fix.line_length == width * 4u &&
      fb->var.red.offset == 0 && fb->var.red.length == 8 &&
      fb->var.green.offset == 8 && fb->var.green.length == 8 &&
      fb->var.blue.offset == 16 && fb->var.blue.length == 8 &&
      fb->var.transp.offset == 24 && fb->var.transp.length == 8) {
    memcpy(fb->memory, rgba, (size_t)width * height * 4u);
    return;
  }

  for (uint32_t y = 0; y < yres; ++y) {
    uint32_t sy = (uint32_t)(((uint64_t)y * height) / yres);
    const uint8_t *src = rgba + (size_t)sy * width * 4u;
    uint8_t *dst = fb->memory + (size_t)(y + yoff) * fb->fix.line_length +
                   (size_t)xoff * bpp;
    for (uint32_t x = 0; x < xres; ++x) {
      uint32_t sx = (uint32_t)(((uint64_t)x * width) / xres);
      const uint8_t *pixel = src + (size_t)sx * 4u;
      uint32_t packed =
          channel(pixel[0], fb->var.red) |
          channel(pixel[1], fb->var.green) |
          channel(pixel[2], fb->var.blue) |
          channel(pixel[3], fb->var.transp);
      if (bpp == 4) {
        memcpy(dst + (size_t)x * 4u, &packed, sizeof(packed));
      } else {
        uint16_t value = (uint16_t)packed;
        memcpy(dst + (size_t)x * 2u, &value, sizeof(value));
      }
    }
  }
}

static int connect_panel(int port) {
  struct sockaddr_in address;
  memset(&address, 0, sizeof(address));
  address.sin_family = AF_INET;
  address.sin_port = htons((uint16_t)port);
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);

  for (int attempt = 0; attempt < 30; ++attempt) {
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return -1;
    if (connect(fd, (struct sockaddr *)&address, sizeof(address)) == 0) return fd;
    int error = errno;
    close(fd);
    if (attempt == 29) {
      fprintf(stderr, "[iDker-fb] connect to 127.0.0.1:%d failed: %s\n",
              port, strerror(error));
      return -1;
    }
    sleep(1);
  }
  return -1;
}

static float normalize(int value, struct input_absinfo abs) {
  if (abs.maximum <= abs.minimum) return 0.0f;
  float result = (float)(value - abs.minimum) / (float)(abs.maximum - abs.minimum);
  if (result < 0.0f) result = 0.0f;
  if (result > 1.0f) result = 1.0f;
  return result;
}

static int touch_open(struct touch_input *touch, const char *path) {
  memset(touch, 0, sizeof(*touch));
  touch->fd = -1;
  touch->slot = 0;
  if (!path || !*path) return 0;

  touch->fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (touch->fd < 0) {
    fprintf(stderr, "[iDker-fb] cannot open touch device %s: %s\n",
            path, strerror(errno));
    return -1;
  }
  if (ioctl(touch->fd, EVIOCGABS(ABS_MT_POSITION_X), &touch->xabs) == 0 &&
      ioctl(touch->fd, EVIOCGABS(ABS_MT_POSITION_Y), &touch->yabs) == 0) {
    touch->use_mt = 1;
  } else if (ioctl(touch->fd, EVIOCGABS(ABS_X), &touch->xabs) == 0 &&
             ioctl(touch->fd, EVIOCGABS(ABS_Y), &touch->yabs) == 0) {
    touch->use_mt = 0;
  } else {
    fprintf(stderr, "[iDker-fb] touch device has no absolute X/Y axes\n");
    close(touch->fd);
    touch->fd = -1;
    return -1;
  }
  fprintf(stderr, "[iDker-fb] touch input: %s (%s)\n", path,
          touch->use_mt ? "multitouch" : "single-touch");
  return 0;
}

static int send_touch(int socket_fd, struct touch_input *touch, int slot) {
  struct touch_contact *contact = &touch->contacts[slot];
  uint8_t packet[20] = {0};
  put32(packet, IDTC);
  put32(packet + 4, (uint32_t)slot);
  put32(packet + 8, (uint32_t)contact->phase);
  float x = normalize(contact->x, touch->xabs);
  float y = normalize(contact->y, touch->yabs);
  memcpy(packet + 12, &x, sizeof(x));
  memcpy(packet + 16, &y, sizeof(y));
  return write_full(socket_fd, packet, sizeof(packet));
}

static int process_input(int socket_fd, struct touch_input *touch) {
  struct input_event events[16];
  ssize_t bytes = read(touch->fd, events, sizeof(events));
  if (bytes < 0) {
    if (errno == EAGAIN || errno == EINTR) return 0;
    return -1;
  }
  if (!bytes) return 0;
  size_t count = (size_t)bytes / sizeof(events[0]);
  for (size_t i = 0; i < count; ++i) {
    struct input_event *event = &events[i];
    if (event->type == EV_ABS) {
      if (touch->use_mt && event->code == ABS_MT_SLOT) {
        touch->slot = event->value;
        if (touch->slot < 0 || touch->slot >= MAX_TOUCHES) touch->slot = -1;
      } else if (touch->use_mt && event->code == ABS_MT_TRACKING_ID) {
        if (touch->slot < 0) continue;
        struct touch_contact *contact = &touch->contacts[touch->slot];
        if (event->value >= 0) {
          contact->active = 1;
          contact->phase = 0;
          contact->dirty = 1;
        } else if (contact->active) {
          contact->active = 0;
          contact->phase = 2;
          contact->dirty = 1;
        }
      } else if (touch->use_mt && event->code == ABS_MT_POSITION_X) {
        if (touch->slot < 0) continue;
        struct touch_contact *contact = &touch->contacts[touch->slot];
        contact->x = event->value;
        if (contact->active) contact->dirty = 1;
      } else if (touch->use_mt && event->code == ABS_MT_POSITION_Y) {
        if (touch->slot < 0) continue;
        struct touch_contact *contact = &touch->contacts[touch->slot];
        contact->y = event->value;
        if (contact->active) contact->dirty = 1;
      } else if (!touch->use_mt && event->code == ABS_X) {
        struct touch_contact *contact = &touch->contacts[0];
        contact->x = event->value;
        if (contact->active) contact->dirty = 1;
      } else if (!touch->use_mt && event->code == ABS_Y) {
        struct touch_contact *contact = &touch->contacts[0];
        contact->y = event->value;
        if (contact->active) contact->dirty = 1;
      }
    } else if (!touch->use_mt && event->type == EV_KEY && event->code == BTN_TOUCH) {
      struct touch_contact *contact = &touch->contacts[0];
      if (event->value) {
        contact->active = 1;
        contact->phase = 0;
      } else if (contact->active) {
        contact->active = 0;
        contact->phase = 2;
      }
      contact->dirty = 1;
    } else if (event->type == EV_SYN && event->code == SYN_REPORT) {
      for (int slot = 0; slot < MAX_TOUCHES; ++slot) {
        struct touch_contact *contact = &touch->contacts[slot];
        if (!contact->dirty) continue;
        if (send_touch(socket_fd, touch, slot) < 0) return -1;
        contact->dirty = 0;
        if (contact->active) contact->phase = 1;
      }
    }
  }
  return 0;
}

int main(int argc, char **argv) {
  const char *fb_path = getenv("IDKER_FBDEV");
  const char *touch_path = getenv("IDKER_TOUCHDEV");
  int port = 27042;

  for (int i = 1; i < argc; ++i) {
    if (!strcmp(argv[i], "--fbdev") && i + 1 < argc) fb_path = argv[++i];
    else if (!strcmp(argv[i], "--touch") && i + 1 < argc) touch_path = argv[++i];
    else if (!strcmp(argv[i], "--port") && i + 1 < argc) port = atoi(argv[++i]);
    else {
      fprintf(stderr, "usage: %s [--fbdev PATH] [--touch EVENT] [--port PORT]\n", argv[0]);
      return 2;
    }
  }
  if (port < 1 || port > 65535) {
    fprintf(stderr, "[iDker-fb] invalid panel port\n");
    return 2;
  }

  struct framebuffer fb;
  if (framebuffer_open(&fb, fb_path) < 0) return 1;
  struct touch_input touch;
  if (touch_open(&touch, touch_path) < 0) {
    touch.fd = -1;
    fprintf(stderr, "[iDker-fb] continuing with display output only\n");
  }

  int socket_fd = connect_panel(port);
  if (socket_fd < 0) {
    if (touch.fd >= 0) close(touch.fd);
    framebuffer_close(&fb);
    return 1;
  }
  fprintf(stderr, "[iDker-fb] connected to iDroid panel link on port %d\n", port);

  int running = 1;
  while (running) {
    struct pollfd fds[2] = {
      {.fd = socket_fd, .events = POLLIN},
      {.fd = touch.fd, .events = POLLIN}
    };
    nfds_t nfds = touch.fd >= 0 ? 2 : 1;
    int ready = poll(fds, nfds, -1);
    if (ready < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (fds[0].revents & (POLLERR | POLLHUP | POLLNVAL)) break;
    if (fds[0].revents & POLLIN) {
      uint8_t header[16];
      int got = read_full(socket_fd, header, sizeof(header));
      if (got <= 0) break;
      uint32_t magic = get32(header);
      uint32_t a = get32(header + 4);
      uint32_t b = get32(header + 8);
      if (magic == IDPW) {
        int blank = a ? FB_BLANK_UNBLANK : FB_BLANK_POWERDOWN;
        if (ioctl(fb.fd, FBIOBLANK, blank) < 0 && errno != EINVAL && errno != ENOTTY) {
          fprintf(stderr, "[iDker-fb] framebuffer blank control failed: %s\n", strerror(errno));
        }
        fprintf(stderr, "[iDker-fb] display power: %s\n", a ? "on" : "off");
      } else if (magic == IDFB || magic == IDCB) {
        /* Check before multiplying: untrusted dimensions must not wrap u64. */
        const int invalid_frame = magic == IDFB && (!a || !b);
        const int oversized = b && (uint64_t)a > MAX_FRAME_BYTES / 4ull / (uint64_t)b;
        if (invalid_frame || oversized) {
          fprintf(stderr, "[iDker-fb] invalid image dimensions %ux%u\n", a, b);
          break;
        }
        uint64_t size = (uint64_t)a * (uint64_t)b * 4ull;
        if (magic == IDCB) {
          got = discard_full(socket_fd, (size_t)size);
          if (got <= 0) break;
          continue;
        }
        uint8_t *pixels = malloc((size_t)size);
        if (!pixels) {
          fprintf(stderr, "[iDker-fb] frame allocation failed\n");
          break;
        }
        got = read_full(socket_fd, pixels, (size_t)size);
        if (got > 0) render(&fb, a, b, pixels);
        free(pixels);
        if (got <= 0) break;
      } else if (magic == IDCX) {
        uint8_t color_matrix[9 * sizeof(float)];
        got = read_full(socket_fd, color_matrix, sizeof(color_matrix));
        if (got <= 0) break;
      } else if (magic == IDCP || magic == IDTS || magic == IDSR ||
                 magic == IDKL || magic == IDGE || magic == IDGC ||
                 magic == IDGV || magic == IDGL) {
        /* Known HostLink header-only events; all records have a 16-byte header. */
        continue;
      } else {
        /*
         * Do not guess payload lengths for unknown records. A future message
         * may carry data after the 16-byte header, so continuing would
         * desynchronize the TCP stream.
         */
        fprintf(stderr, "[iDker-fb] unsupported HostLink message 0x%08x\n", magic);
        break;
      }
    }
    if (nfds == 2 && (fds[1].revents & POLLIN)) {
      if (process_input(socket_fd, &touch) < 0) break;
    }
    if (nfds == 2 && (fds[1].revents & (POLLERR | POLLHUP | POLLNVAL))) {
      close(touch.fd);
      touch.fd = -1;
      fds[1].fd = -1;
      nfds = 1;
    }
  }

  fprintf(stderr, "[iDker-fb] panel link closed\n");
  close(socket_fd);
  if (touch.fd >= 0) close(touch.fd);
  framebuffer_close(&fb);
  return running ? 0 : 1;
}
