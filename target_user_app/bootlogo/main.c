#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>
#include <stdint.h>
#include <string.h>
#include <sys/mman.h>
#include <drm_fourcc.h>
#include <signal.h>

struct drm_buffer {
    uint32_t width;
    uint32_t height;
    uint32_t handle;
    uint32_t pitch;
    uint64_t size;
    uint8_t *map;
};

struct drm_display {
    uint32_t connector_id;
    uint32_t encoder_id;
    uint32_t crtc_id;
    uint32_t old_fb_id;
    uint32_t old_x;
    uint32_t old_y;
    drmModeModeInfo mode;
};

static int drm_buffer_create(int fd, struct drm_buffer *buf)
{
    uint64_t offset;
    int ret;

    /* 创建 Dumb Buffer */
    ret = drmModeCreateDumbBuffer(fd,
                                  buf->width,
                                  buf->height,
                                  32, 0,
                                  &buf->handle,
                                  &buf->pitch,
                                  &buf->size);
    if (ret < 0) {
        fprintf(stderr, "drmModeCreateDumbBuffer: %s\n",
                strerror(-ret));
        return -1;
    }

    /* 获取缓冲区映射偏移量 */
    ret = drmModeMapDumbBuffer(fd, buf->handle, &offset);
    if (ret < 0) {
        fprintf(stderr, "drmModeMapDumbBuffer: %s\n",
                strerror(-ret));
        drmModeDestroyDumbBuffer(fd, buf->handle);
        return -1;
    }

    /* 映射到用户空间 */
    buf->map = mmap(NULL, buf->size,
                    PROT_READ | PROT_WRITE,
                    MAP_SHARED, fd, offset);

    if (buf->map == MAP_FAILED) {
        perror("mmap");
        drmModeDestroyDumbBuffer(fd, buf->handle);
        return -1;
    }

    printf("\nDumb Buffer created:\n");
    printf("Width: %u\n", buf->width);
    printf("Height: %u\n", buf->height);
    printf("Handle: %u\n", buf->handle);
    printf("Pitch: %u\n", buf->pitch);
    printf("Size: %llu bytes\n",
           (unsigned long long)buf->size);
    printf("Map address: %p\n", (void *)buf->map);

    return 0;
}

static void drm_buffer_destroy(int fd, struct drm_buffer *buf)
{
    munmap(buf->map, buf->size);
    drmModeDestroyDumbBuffer(fd, buf->handle);
}

static int drm_show_resources(int fd, struct drm_display *display)
{
    drmModeResPtr res;
    drmModeConnectorPtr conn;
    drmModeEncoderPtr enc;
    drmModeCrtcPtr crtc;
    int i, j;

    /* 获取 DRM 资源 */
    res = drmModeGetResources(fd);
    if (!res) {
        perror("drmModeGetResources");
        return -1;
    }

    printf("\nDRM resources:\n");
    printf("Connectors: %d\n", res->count_connectors);
    printf("Encoders: %d\n", res->count_encoders);
    printf("CRTCs: %d\n", res->count_crtcs);
    printf("Framebuffers: %d\n", res->count_fbs);

    /* 遍历显示接口 */
    for (i = 0; i < res->count_connectors; i++) {
        conn = drmModeGetConnector(fd, res->connectors[i]);
        if (!conn) {
            perror("drmModeGetConnector");
            continue;
        }

        const char *name =
            drmModeGetConnectorTypeName(conn->connector_type);

        printf("\nConnector ID: %u\n", conn->connector_id);
        printf("Name: %s-%u\n",
               name ? name : "Unknown",
               conn->connector_type_id);
        printf("Connected: %s\n",
               conn->connection == DRM_MODE_CONNECTED ?
               "yes" : "no");
        printf("Encoder ID: %u\n", conn->encoder_id);

        /* 遍历支持的显示模式 */
        printf("Supported modes:\n");

        for (j = 0; j < conn->count_modes; j++) {
            drmModeModeInfoPtr mode = &conn->modes[j];

            printf("  %ux%u @ %u Hz\n",
                   mode->hdisplay,
                   mode->vdisplay,
                   mode->vrefresh);
        }

        if (conn->connection == DRM_MODE_CONNECTED &&
            conn->encoder_id && !display->connector_id) {
            display->connector_id = conn->connector_id;
            display->encoder_id = conn->encoder_id;
        }
        
        drmModeFreeConnector(conn);
    }

    /* 遍历编码器 */
    for (i = 0; i < res->count_encoders; i++) {
        enc = drmModeGetEncoder(fd, res->encoders[i]);
        if (!enc) {
            perror("drmModeGetEncoder");
            continue;
        }

        printf("\nEncoder ID: %u\n", enc->encoder_id);
        printf("CRTC ID: %u\n", enc->crtc_id);

        if (enc->encoder_id == display->encoder_id) {
            display->crtc_id = enc->crtc_id;
        }
        
        drmModeFreeEncoder(enc);
    }

    /* 遍历显示控制器 */
    for (i = 0; i < res->count_crtcs; i++) {
        crtc = drmModeGetCrtc(fd, res->crtcs[i]);
        if (!crtc) {
            perror("drmModeGetCrtc");
            continue;
        }

        printf("\nCRTC ID: %u\n", crtc->crtc_id);
        printf("Framebuffer ID: %u\n", crtc->buffer_id);

        if (crtc->mode_valid) {
            printf("Current mode: %ux%u @ %u Hz\n",
                   crtc->mode.hdisplay,
                   crtc->mode.vdisplay,
                   crtc->mode.vrefresh);
        }

        if (crtc->crtc_id == display->crtc_id &&
            crtc->mode_valid) {
            display->old_fb_id = crtc->buffer_id;
            display->old_x = crtc->x;
            display->old_y = crtc->y;
            display->mode = crtc->mode;
        }
        
        drmModeFreeCrtc(crtc);
    }

    drmModeFreeResources(res);

    if (!display->old_fb_id ||
        !display->mode.hdisplay ||
        !display->mode.vdisplay) {
        fprintf(stderr, "No active display found\n");
        return -1;
    }

    return 0;
    }

static void drm_buffer_fill(struct drm_buffer *buf, uint32_t color)
{
    uint32_t x, y;

    for (y = 0; y < buf->height; y++) {
        uint32_t *row =
            (uint32_t *)(buf->map + y * buf->pitch);

        for (x = 0; x < buf->width; x++) {
            row[x] = color;
        }
    }
}

static int drm_buffer_load_logo(struct drm_buffer *buf)
{
    const uint32_t logo_width = 720;
    const uint32_t logo_height = 720;
    uint32_t x_offset, y_offset;
    uint32_t y;
    FILE *fp;

    /* 检查图片尺寸 */
    if (logo_width > buf->width ||
        logo_height > buf->height) {
        fprintf(stderr, "Logo is too large\n");
        return -1;
    }

    /* 打开图片文件 */
    fp = fopen("/usr/share/bootlogo/logo.raw", "rb");
    if (!fp) {
        perror("fopen logo.raw");
        return -1;
    }

    /* 计算居中位置 */
    x_offset = (buf->width - logo_width) / 2;
    y_offset = (buf->height - logo_height) / 2;

    /* 填充黑色背景 */
    drm_buffer_fill(buf, 0x00000000);

    /* 逐行读取图片 */
    for (y = 0; y < logo_height; y++) {
        uint8_t *row = buf->map
                     + (y + y_offset) * buf->pitch
                     + x_offset * 4;

        if (fread(row, 4, logo_width, fp) != logo_width) {
            fprintf(stderr, "Failed to read logo row %u\n", y);
            fclose(fp);
            return -1;
        }
    }

    fclose(fp);

    printf("Logo loaded: %ux%u at (%u, %u)\n",
           logo_width, logo_height,
           x_offset, y_offset);

    return 0;
}

static int drm_display_logo(int fd,
                            struct drm_display *display,
                            struct drm_buffer *buf)
{
    uint32_t handles[4] = {buf->handle};
    uint32_t pitches[4] = {buf->pitch};
    uint32_t offsets[4] = {0};
    uint32_t fb_id;
    int ret;
    sigset_t mask;
    int signo;
    int wait_ret;

    /* 设置退出信号 */
    sigemptyset(&mask);
    sigaddset(&mask, SIGINT);
    sigaddset(&mask, SIGTERM);

    if (sigprocmask(SIG_BLOCK, &mask, NULL) < 0) {
        perror("sigprocmask");
        return -1;
    }

    /* 创建 DRM Framebuffer */
    ret = drmModeAddFB2(fd,
                        buf->width,
                        buf->height,
                        DRM_FORMAT_XRGB8888,
                        handles,
                        pitches,
                        offsets,
                        &fb_id,
                        0);
    if (ret < 0) {
        fprintf(stderr, "drmModeAddFB2: %s\n",
                strerror(-ret));
        return -1;
    }

    printf("New Framebuffer ID: %u\n", fb_id);

    /* 切换显示画面 */
    ret = drmModeSetCrtc(fd,
                         display->crtc_id,
                         fb_id,
                         0, 0,
                         &display->connector_id,
                         1,
                         &display->mode);
    if (ret < 0) {
        fprintf(stderr, "drmModeSetCrtc: %s\n",
                strerror(-ret));
        drmModeRmFB(fd, fb_id);
        return -1;
    }

    printf("Displaying boot logo...\n");
    fflush(stdout);

    /* 等待退出信号 */
    wait_ret = sigwait(&mask, &signo);
    if (wait_ret != 0) {
        fprintf(stderr, "sigwait: %s\n", strerror(wait_ret));
    } else {
        printf("Received signal %d, exiting...\n", signo);
    }

    /* 恢复原来的显示画面 */
    ret = drmModeSetCrtc(fd,
                         display->crtc_id,
                         display->old_fb_id,
                         display->old_x,
                         display->old_y,
                         &display->connector_id,
                         1,
                         &display->mode);
    if (ret < 0) {
        fprintf(stderr, "Restore CRTC: %s\n",
                strerror(-ret));
    }

    drmModeRmFB(fd, fb_id);

    return (ret < 0 || wait_ret != 0) ? -1 : 0;
}

int main(void)
{
    int fd;
    drmVersionPtr version;

    struct drm_buffer buf = {0};
    struct drm_display display = {0};
    int ret;
    
    /* 打开 DRM 设备 */
    fd = open("/dev/dri/card0", O_RDWR);
    if (fd < 0) {
        perror("open /dev/dri/card0");
        return 1;
    }

    /* 获取 DRM 驱动版本信息 */
    version = drmGetVersion(fd);
    if (!version) {
        perror("drmGetVersion");
        close(fd);
        return 1;
    }

    printf("DRM driver: %s\n", version->name);
    printf("DRM version: %d.%d.%d\n",
           version->version_major,
           version->version_minor,
           version->version_patchlevel);

    drmFreeVersion(version);

    if (drm_show_resources(fd, &display) < 0) {
        close(fd);
        return 1;
    }

    buf.width = display.mode.hdisplay;
    buf.height = display.mode.vdisplay;

    if (drm_buffer_create(fd, &buf) < 0) {
        close(fd);
        return 1;
    }

    /* 加载开机 Logo */
    if (drm_buffer_load_logo(&buf) < 0) {
        drm_buffer_destroy(fd, &buf);
        close(fd);
        return 1;
    }

    ret = drm_display_logo(fd, &display, &buf);

    drm_buffer_destroy(fd, &buf);
    close(fd);

    return ret < 0 ? 1 : 0;
}