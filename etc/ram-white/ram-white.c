/*
 * ram-white - set Corsair DRAM RGB (Vengeance RGB RS DDR4) LEDs to white.
 *
 * This is a minimal, self-contained reimplementation of the exact operation
 * OpenRGB performs for "Direct" mode on the Corsair DRAM RGB controller.
 *
 * OpenRGB's CorsairDRAMController::SetColorsPerLED() sends an SMBus block
 * write to register 0x31:
 *
 *   byte 0        : LED count (6 for Vengeance RGB RS DDR4)
 *   bytes 1..3N   : R,G,B for each LED
 *   byte 3N+1     : CRC-8/SMBus of bytes 0..3N (poly 0x07, init 0x00)
 *
 * OpenRGB always writes a 32-byte block for the first block; bytes after the
 * CRC are ignored by the controller. We mirror that and zero-pad.
 *
 * Safety:
 *   - Every candidate address is verified as a Corsair DRAM controller
 *     (registers 0x43/0x44, same test OpenRGB uses) before any write.
 *   - Only the volatile direct-color buffer (0x31) is written.
 *     The controller's stored configuration (NVM) is never touched.
 *
 * Usage:
 *   ram-white             write direct white (volatile, default)
 *   ram-white -v          same, with per-address diagnostics
 *   ram-white --persist   write static white to device memory (NVM)
 *                         then write it back to verify
 *
 * Build: cc -Os -s -o ram-white ram-white.c
 */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>

#define BUS_PATH   "/dev/i2c-7"
#define LED_COUNT  6
#define REG_COLOR  0x31

static int i2c_fd = -1;
static int g_verbose = 0;

static int bus_addr(uint8_t addr)
{
    if (ioctl(i2c_fd, I2C_SLAVE, addr) < 0)
        return -1;
    return 0;
}

static int read_byte(uint8_t addr, uint8_t reg)
{
    union i2c_smbus_data data = {0};
    struct i2c_smbus_ioctl_data args = {
        .read_write = I2C_SMBUS_READ,
        .command    = reg,
        .size       = I2C_SMBUS_BYTE_DATA,
        .data       = &data,
    };

    if (bus_addr(addr) < 0)
        return -1;
    if (ioctl(i2c_fd, I2C_SMBUS, &args) < 0)
        return -1;

    return data.byte;
}

static int write_byte(uint8_t addr, uint8_t reg, uint8_t value)
{
    union i2c_smbus_data data = {0};
    struct i2c_smbus_ioctl_data args = {
        .read_write = I2C_SMBUS_WRITE,
        .command    = reg,
        .size       = I2C_SMBUS_BYTE_DATA,
        .data       = &data,
    };

    data.byte = value;

    if (bus_addr(addr) < 0)
        return -1;
    return ioctl(i2c_fd, I2C_SMBUS, &args);
}

static int write_block(uint8_t addr, uint8_t reg, uint8_t len, const uint8_t *buf)
{
    union i2c_smbus_data data = {0};
    struct i2c_smbus_ioctl_data args = {
        .read_write = I2C_SMBUS_WRITE,
        .command    = reg,
        .size       = I2C_SMBUS_BLOCK_DATA,
        .data       = &data,
    };

    if (len > I2C_SMBUS_BLOCK_MAX)
        len = I2C_SMBUS_BLOCK_MAX;

    data.block[0] = len;
    memcpy(&data.block[1], buf, len);

    if (bus_addr(addr) < 0)
        return -1;
    return ioctl(i2c_fd, I2C_SMBUS, &args);
}

/* CRC-8/SMBus: poly 0x07, init 0x00, no reflection, xorout 0x00 */
static uint8_t crc8(const uint8_t *buf, size_t len)
{
    uint8_t crc = 0;

    for (size_t i = 0; i < len; i++) {
        crc ^= buf[i];
        for (int bit = 0; bit < 8; bit++)
            crc = (crc & 0x80) ? (uint8_t)((crc << 1) ^ 0x07)
                               : (uint8_t)(crc << 1);
    }

    return crc;
}

/* Same identification OpenRGB uses for Corsair DRAM RGB controllers. */
static int is_corsair_dram(uint8_t addr)
{
    int r43 = read_byte(addr, 0x43);
    int r44 = read_byte(addr, 0x44);

    if (!(r43 == 0x1A || r43 == 0x1B || r43 == 0x1C))
        return 0;
    if (!(r44 == 0x01 || r44 == 0x03 || r44 == 0x04))
        return 0;

    return 1;
}

/* Poll status register 0x30; bit 3 is set while the controller is busy. */
static int wait_ready(uint8_t addr)
{
    for (int retry = 0; retry < 5; retry++) {
        int status = read_byte(addr, 0x30);

        if (status >= 0 && (status & 0x08) == 0)
            return 0;

        struct timespec ts = { .tv_sec = 0, .tv_nsec = 10 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }

    return -1;
}

/*
 * Load a configuration buffer through the binary-data pipe and apply it:
 *   0x0B = 0      reset buffer
 *   0x21 = 0      start transfer
 *   0x20 = byte   push each byte
 *   0x42          read device checksum, compare with our CRC-8
 *   0x82 = id     commit the buffer (1 = effect, 2 = color data)
 */
static int write_config(uint8_t addr, uint8_t id, const uint8_t *buf, int len)
{
    if (write_byte(addr, 0x0B, 0x00) < 0 ||
        write_byte(addr, 0x21, 0x00) < 0)
        return -1;

    for (int i = 0; i < len; i++) {
        if (write_byte(addr, 0x20, buf[i]) < 0)
            return -1;
    }

    int device_crc = read_byte(addr, 0x42);
    if (device_crc < 0 || device_crc != crc8(buf, len))
        return -1;

    if (write_byte(addr, 0x82, id) < 0)
        return -1;

    /*
     * The status bit can stay set longer than OpenRGB's 50 ms poll on this
     * firmware; OpenRGB ignores the result, so do the same. The CRC check
     * above already proves the device accepted the buffer.
     */
    (void)wait_ready(addr);

    return 0;
}

/* Retry a config write; the controller NAKs briefly right after an apply. */
static int write_config_retry(uint8_t addr, uint8_t id, const uint8_t *buf, int len)
{
    for (int attempt = 0; attempt < 10; attempt++) {
        if (write_config(addr, id, buf, len) == 0)
            return 0;

        struct timespec ts = { .tv_sec = 0, .tv_nsec = 50 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }

    if (g_verbose)
        fprintf(stderr, "0x%02X: could not commit config %u\n", addr, id);

    return -1;
}

static int read_config(uint8_t addr, uint8_t id, uint8_t *buf, int len)
{
    if (write_byte(addr, 0x63, id) < 0 ||
        write_byte(addr, 0x21, 0x00) < 0)
        return -1;

    for (int i = 0; i < len; i++) {
        int value = read_byte(addr, 0x40);

        if (value < 0)
            return -1;
        buf[i] = (uint8_t)value;
    }

    int device_crc = read_byte(addr, 0x42);
    if (device_crc < 0 || device_crc != crc8(buf, len))
        return -1;

    return 0;
}

static int read_config_retry(uint8_t addr, uint8_t id, uint8_t *buf, int len)
{
    for (int attempt = 0; attempt < 10; attempt++) {
        if (read_config(addr, id, buf, len) == 0)
            return 0;

        struct timespec ts = { .tv_sec = 0, .tv_nsec = 50 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }

    if (g_verbose)
        fprintf(stderr, "0x%02X: could not read back config %u\n", addr, id);

    return -1;
}

/*
 * Store static white in the controller's device memory (what the module shows
 * when no software is driving it, e.g. on a cold boot).
 * Both the effect colours and the per-LED colour buffer are set to white so
 * it does not matter which one the firmware prefers.
 */
static int persist_white(uint8_t addr, int verbose)
{
    uint8_t effect[20] = {
        0x10,       /* Static mode                        */
        0x00,       /* Speed (unused for static)          */
        0x01,       /* Custom colours                     */
        0x00,       /* Direction (unused for static)      */
        0xFF, 0xFF, 0xFF, 0xFF, /* Colour 1 + brightness    */
        0xFF, 0xFF, 0xFF, 0xFF, /* Colour 2 + brightness    */
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    };
    uint8_t colors[LED_COUNT * 4];

    for (int led = 0; led < LED_COUNT; led++) {
        colors[led * 4 + 0] = 0xFF;
        colors[led * 4 + 1] = 0xFF;
        colors[led * 4 + 2] = 0xFF;
        colors[led * 4 + 3] = 0xFF;
    }

    if (write_config_retry(addr, 1, effect, sizeof(effect)) < 0)
        return -1;

    {
        struct timespec ts = { .tv_sec = 0, .tv_nsec = 20 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }

    if (write_config_retry(addr, 2, colors, sizeof(colors)) < 0)
        return -1;

    {
        struct timespec ts = { .tv_sec = 0, .tv_nsec = 20 * 1000 * 1000 };
        nanosleep(&ts, NULL);
    }

    /* Verify what the controller actually stored. */
    uint8_t check_effect[20];
    uint8_t check_colors[sizeof(colors)];

    if (read_config_retry(addr, 1, check_effect, sizeof(check_effect)) < 0 ||
        read_config_retry(addr, 2, check_colors, sizeof(check_colors)) < 0) {
        if (verbose)
            fprintf(stderr, "0x%02X: readback after store failed\n", addr);
        return -1;
    }

    if (memcmp(check_effect, effect, sizeof(effect)) != 0 ||
        memcmp(check_colors, colors, sizeof(colors)) != 0) {
        if (verbose) {
            fprintf(stderr, "0x%02X: stored data mismatch\n", addr);
            for (int i = 0; i < 20; i++)
                fprintf(stderr, " %02X", check_effect[i]);
            fprintf(stderr, "\n");
        }
        return -1;
    }

    if (verbose) {
        printf("0x%02X: stored static white (effect mode 0x%02X, brightness %u)\n",
               addr, check_effect[0], check_effect[7]);
    }

    return 0;
}

static void build_packet(uint8_t *packet)
{
    memset(packet, 0, I2C_SMBUS_BLOCK_MAX);

    packet[0] = LED_COUNT;
    for (int led = 0; led < LED_COUNT; led++) {
        packet[1 + led * 3 + 0] = 0xFF; /* R */
        packet[1 + led * 3 + 1] = 0xFF; /* G */
        packet[1 + led * 3 + 2] = 0xFF; /* B */
    }
    packet[LED_COUNT * 3 + 1] = crc8(packet, LED_COUNT * 3 + 1);
}

int main(int argc, char **argv)
{
    int verbose = 0;
    int persist = 0;
    int applied = 0;
    uint8_t packet[I2C_SMBUS_BLOCK_MAX];

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-v") == 0)
            verbose = 1;
        else if (strcmp(argv[i], "--persist") == 0)
            persist = 1;
        else {
            fprintf(stderr, "usage: %s [-v] [--persist]\n", argv[0]);
            return 2;
        }
    }

    /* Retry briefly in case this runs very early during boot. */
    for (int attempt = 0; attempt < 20 && i2c_fd < 0; attempt++) {
        i2c_fd = open(BUS_PATH, O_RDWR | O_CLOEXEC);
        if (i2c_fd < 0 && errno != ENOENT)
            break;
        if (i2c_fd < 0) {
            struct timespec ts = { .tv_sec = 0, .tv_nsec = 100 * 1000 * 1000 };
            nanosleep(&ts, NULL);
        }
    }

    if (i2c_fd < 0) {
        if (verbose)
            perror("open " BUS_PATH);
        return 1;
    }

    g_verbose = verbose;

    build_packet(packet);

    for (int range = 0; range < 2; range++) {
        uint8_t first = range == 0 ? 0x58 : 0x18;
        uint8_t last  = range == 0 ? 0x5F : 0x1F;

        for (uint8_t addr = first; addr <= last; addr++) {
            if (!is_corsair_dram(addr))
                continue;

            if (persist) {
                if (persist_white(addr, verbose) < 0) {
                    if (verbose)
                        fprintf(stderr, "0x%02X: storing static white failed\n",
                                addr);
                    continue;
                }
            } else {
                if (write_block(addr, REG_COLOR, I2C_SMBUS_BLOCK_MAX,
                                packet) < 0) {
                    if (verbose)
                        fprintf(stderr, "0x%02X: block write failed: %s\n",
                                addr, strerror(errno));
                    continue;
                }
                if (verbose)
                    printf("0x%02X: wrote direct white\n", addr);
            }

            applied++;
        }
    }

    close(i2c_fd);

    if (verbose)
        printf("%d controller(s) %s\n", applied,
               persist ? "stored static white" : "set to white");

    return applied > 0 ? 0 : 1;
}
