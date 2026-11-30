// SPDX-License-Identifier: GPL-2.0
/*
 * mtktile-test: correctness + timing of sampling MediaTek MM21
 * (DRM_FORMAT_MOD_MTK_16L_32S_TILE) frames through EGL dmabuf import on
 * panfrost, the way Firefox imports VA-API frames: separate R8 (Y) and GR88
 * (UV) images. Each iteration renders into one FBO: a constant-colour quad,
 * then the Y plane, then the UV plane (sampling a freshly imported image
 * mid-pass), and checks every pixel. Run against another Mesa with
 * LD_LIBRARY_PATH.
 *   mtktile-test [ITER [CARD]]   (default 50, /dev/dri/card2)
 * MODE=kwin: import once, re-bind as GL_TEXTURE_2D, new content each frame
 * (KWin 6.3's NV12 path), checked every iteration.
 * Build: cc -O2 -o mtktile-test mtktile-test.c $(pkg-config --cflags --libs egl glesv2 gbm libdrm)
 */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#include <drm_fourcc.h>
#ifndef DRM_FORMAT_MOD_MTK_16L_32S_TILE	/* libdrm < 2.4.125 (Debian trixie) */
#define DRM_FORMAT_MOD_MTK_16L_32S_TILE ((0x0bULL << 56) | 0x1ULL)
#endif
#include <gbm.h>
#include <xf86drm.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#ifndef W	/* luma width/height; multiples of the 16x32 tile; -DW= -DH= */
#define W 256
#endif
#ifndef H
#define H 256
#endif

static double now(void)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec + t.tv_nsec / 1e9;
}

/* frame content; MODE=kwin changes it every iteration (seed) */
static int seed;
static uint8_t ly(int x, int y) { return (x * 7 + y * 13 + seed * 29) & 0xff; }
static uint8_t lu(int x, int y) { return (x * 3 + y * 5 + 40 + seed * 17) & 0xff; }
static uint8_t lv(int x, int y) { return (x * 11 + y + 90 + seed * 41) & 0xff; }

/* MM21: Y 16x32-byte tiles, UV 16x16-byte tiles (8 UV pairs), row-major */
static void fill_mm21(uint8_t *p, int pitch)
{
	int tpr = pitch / 16;

	for (int y = 0; y < H; y++)
		for (int x = 0; x < W; x++)
			p[((y / 32) * tpr + x / 16) * 512 + (y % 32) * 16 + x % 16] = ly(x, y);
	uint8_t *uv = p + pitch * H;
	for (int y = 0; y < H / 2; y++)
		for (int x = 0; x < W / 2; x++) {
			size_t o = ((y / 16) * tpr + x / 8) * 256 + (y % 16) * 16 + (x % 8) * 2;
			uv[o] = lu(x, y);
			uv[o + 1] = lv(x, y);
		}
}

static GLuint prog(const char *fs_src)
{
	static const char *vs =
		"#version 300 es\nin vec2 pos; out vec2 tc;\n"
		"void main() { tc = pos * 0.5 + 0.5; gl_Position = vec4(pos, 0, 1); }\n";
	GLuint p = glCreateProgram();
	const char *src[2] = { vs, fs_src };
	GLenum ty[2] = { GL_VERTEX_SHADER, GL_FRAGMENT_SHADER };

	for (int i = 0; i < 2; i++) {
		GLuint s = glCreateShader(ty[i]);
		GLint ok;

		glShaderSource(s, 1, &src[i], NULL);
		glCompileShader(s);
		glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
		if (!ok) { char l[512]; glGetShaderInfoLog(s, 512, NULL, l); fprintf(stderr, "%s\n", l); exit(1); }
		glAttachShader(p, s);
	}
	glBindAttribLocation(p, 0, "pos");
	glLinkProgram(p);
	return p;
}

int main(int argc, char **argv)
{
	int iters = argc > 1 ? atoi(argv[1]) : 50;
	const char *card = argc > 2 ? argv[2] : "/dev/dri/card2";
	int fd = open(card, O_RDWR);
	struct gbm_device *gbm = fd >= 0 ? gbm_create_device(fd) : NULL;

	if (!gbm) { perror(card); return 1; }

	/* the frame: a dumb buffer on the display device (contiguous, as LK/VA frames) */
	struct drm_mode_create_dumb cd = { .width = W, .height = H * 3 / 2, .bpp = 8 };
	if (drmIoctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &cd)) { perror("create dumb"); return 1; }
	struct drm_mode_map_dumb md = { .handle = cd.handle };
	if (drmIoctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &md)) { perror("map dumb"); return 1; }
	uint8_t *map = mmap(NULL, cd.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, md.offset);
	if (map == MAP_FAILED) { perror("mmap"); return 1; }
	int pitch = cd.pitch;
	fill_mm21(map, pitch);
	int dfd;
	if (drmPrimeHandleToFD(fd, cd.handle, DRM_CLOEXEC | DRM_RDWR, &dfd)) { perror("prime"); return 1; }

	PFNEGLGETPLATFORMDISPLAYEXTPROC gpd = (void *)eglGetProcAddress("eglGetPlatformDisplayEXT");
	EGLDisplay dpy = gpd(EGL_PLATFORM_GBM_KHR, gbm, NULL);
	if (!eglInitialize(dpy, NULL, NULL)) { fprintf(stderr, "eglInitialize\n"); return 1; }
	eglBindAPI(EGL_OPENGL_ES_API);
	EGLint ca[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE };
	EGLContext ctx = eglCreateContext(dpy, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, ca);
	if (ctx == EGL_NO_CONTEXT || !eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, ctx)) {
		fprintf(stderr, "context 0x%x\n", eglGetError()); return 1;
	}
	printf("%s / %s, pitch %d\n", glGetString(GL_RENDERER), glGetString(GL_VERSION), pitch);

	PFNEGLCREATEIMAGEKHRPROC ci = (void *)eglGetProcAddress("eglCreateImageKHR");
	PFNEGLDESTROYIMAGEKHRPROC di = (void *)eglGetProcAddress("eglDestroyImageKHR");
	PFNGLEGLIMAGETARGETTEXTURE2DOESPROC tex_img = (void *)eglGetProcAddress("glEGLImageTargetTexture2DOES");
	PFNEGLQUERYDMABUFMODIFIERSEXTPROC qm = (void *)eglGetProcAddress("eglQueryDmaBufModifiersEXT");
	EGLuint64KHR mods[64]; EGLBoolean ext[64]; EGLint n = 0;
	int ext_only = -1;
	qm(dpy, DRM_FORMAT_R8, 64, mods, ext, &n);
	for (int i = 0; i < n; i++)
		if (mods[i] == DRM_FORMAT_MOD_MTK_16L_32S_TILE) ext_only = ext[i];
	printf("R8 + MTK_16L_32S_TILE: %s\n", ext_only < 0 ? "not advertised" : ext_only ? "external only" : "TEXTURE_2D ok");
	GLenum target = ext_only == 1 ? GL_TEXTURE_EXTERNAL_OES : GL_TEXTURE_2D;
	/*
	 * MODE=kwin: what KWin 6.3 does with an NV12 wl_buffer: one EGLImage per
	 * plane (R8, GR88) created once per buffer and re-bound to GL_TEXTURE_2D
	 * on every commit (its YUV shader samples sampler2D), while the client
	 * writes new frames into the same buffer. Checks every iteration.
	 */
	const char *mode = getenv("MODE");
	int kwin = mode && !strncmp(mode, "kwin", 4);
	/*
	 * MODE=kwin-ext: KWin when Mesa reports the planes external-only: the
	 * textures are created on GL_TEXTURE_EXTERNAL_OES, its YUV shader still
	 * samples sampler2D, and updates re-bind to GL_TEXTURE_2D.
	 */
	int kwin_ext = mode && !strcmp(mode, "kwin-ext");
	GLenum tex_target = GL_TEXTURE_2D, upd_target = GL_TEXTURE_2D;
	if (kwin) {
		target = GL_TEXTURE_2D;	/* shader: sampler2D */
		if (kwin_ext)
			tex_target = GL_TEXTURE_EXTERNAL_OES;
		printf("MODE=%s: images imported once, texture target %s, sampler2D, new content every frame\n",
		       mode, kwin_ext ? "EXTERNAL_OES" : "2D");
	} else {
		tex_target = upd_target = target;
	}

	const char *fs_const = "#version 300 es\nprecision highp float; out vec4 o;\nvoid main() { o = vec4(0.25, 0.5, 0.75, 1.0); }\n";
	char fs_tex[512];
	snprintf(fs_tex, sizeof(fs_tex), "#version 300 es\n%sprecision highp float; uniform %s s; in vec2 tc; out vec4 o;\n"
		 "void main() { o = vec4(texture(s, tc).rg, 0.0, 1.0); }\n",
		 target == GL_TEXTURE_2D ? "" : "#extension GL_OES_EGL_image_external_essl3 : require\n",
		 target == GL_TEXTURE_2D ? "sampler2D" : "samplerExternalOES");
	GLuint pc = prog(fs_const), pt = prog(fs_tex);

	/* FBO 3W x H: [0,W) constant, [W,2W) Y, [2W,2W+W/2) x [0,H/2) UV */
	GLuint rt, fbo;
	glGenTextures(1, &rt);
	glBindTexture(GL_TEXTURE_2D, rt);
	glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, 3 * W, H);
	glGenFramebuffers(1, &fbo);
	glBindFramebuffer(GL_FRAMEBUFFER, fbo);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, rt, 0);

	float quad[] = { -1, -1, 1, -1, -1, 1, 1, 1 };
	GLuint vbo, vao;
	glGenVertexArrays(1, &vao); glBindVertexArray(vao);
	glGenBuffers(1, &vbo); glBindBuffer(GL_ARRAY_BUFFER, vbo);
	glBufferData(GL_ARRAY_BUFFER, sizeof(quad), quad, GL_STATIC_DRAW);
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, 0);
	glEnableVertexAttribArray(0);

	uint8_t *px = malloc(3 * W * H * 4);
	long bad = 0;
	double t0 = 0;
	GLuint tex[2];
	glGenTextures(2, tex);
	for (int it = 0; it <= iters; it++) {
		if (it == 1)
			t0 = now();
		EGLint ay[] = { EGL_WIDTH, W, EGL_HEIGHT, H, EGL_LINUX_DRM_FOURCC_EXT, DRM_FORMAT_R8,
			EGL_DMA_BUF_PLANE0_FD_EXT, dfd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, 0,
			EGL_DMA_BUF_PLANE0_PITCH_EXT, pitch,
			EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, (EGLint)(DRM_FORMAT_MOD_MTK_16L_32S_TILE & 0xffffffff),
			EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, (EGLint)(DRM_FORMAT_MOD_MTK_16L_32S_TILE >> 32), EGL_NONE };
		EGLint auv[] = { EGL_WIDTH, W / 2, EGL_HEIGHT, H / 2, EGL_LINUX_DRM_FOURCC_EXT, DRM_FORMAT_GR88,
			EGL_DMA_BUF_PLANE0_FD_EXT, dfd, EGL_DMA_BUF_PLANE0_OFFSET_EXT, pitch * H,
			EGL_DMA_BUF_PLANE0_PITCH_EXT, pitch,
			EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, (EGLint)(DRM_FORMAT_MOD_MTK_16L_32S_TILE & 0xffffffff),
			EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, (EGLint)(DRM_FORMAT_MOD_MTK_16L_32S_TILE >> 32), EGL_NONE };
		static EGLImageKHR iy, iuv;
		if (kwin && it > 0) {
			seed = it;
			fill_mm21(map, pitch);
		}
		if (!kwin || it == 0) {
			iy = ci(dpy, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, NULL, ay);
			iuv = ci(dpy, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, NULL, auv);
		}
		if (iy == EGL_NO_IMAGE_KHR || iuv == EGL_NO_IMAGE_KHR) { fprintf(stderr, "import 0x%x\n", eglGetError()); return 1; }
		GLenum bt = (kwin && it > 0) ? upd_target : tex_target;
		glBindTexture(tex_target, tex[0]); tex_img(bt, iy);
		glTexParameteri(tex_target, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
		glTexParameteri(tex_target, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
		glBindTexture(tex_target, tex[1]); tex_img(bt, iuv);
		glTexParameteri(tex_target, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
		glTexParameteri(tex_target, GL_TEXTURE_MAG_FILTER, GL_NEAREST);

		glBindFramebuffer(GL_FRAMEBUFFER, fbo);
		glViewport(0, 0, 3 * W, H);
		glClearColor(0, 0, 0, 0); glClear(GL_COLOR_BUFFER_BIT);
		glUseProgram(pc); glViewport(0, 0, W, H); glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
		glUseProgram(pt);
		glBindTexture(tex_target, tex[0]); glViewport(W, 0, W, H); glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
		glBindTexture(tex_target, tex[1]); glViewport(2 * W, 0, W / 2, H / 2); glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);

		if (it == 0 || it == iters || kwin) {
			glReadPixels(0, 0, 3 * W, H, GL_RGBA, GL_UNSIGNED_BYTE, px);
			for (int y = 0; y < H; y++)
				for (int x = 0; x < 3 * W; x++) {
					uint8_t *p = px + (y * 3 * W + x) * 4;
					int er = 0, eg = 0, eb = 0, ea = 0;
					if (x < W) { er = 64; eg = 128; eb = 191; ea = 255; }
					else if (x < 2 * W) { er = ly(x - W, y); ea = 255; }
					else if (x < 2 * W + W / 2 && y < H / 2) { er = lu(x - 2 * W, y); eg = lv(x - 2 * W, y); ea = 255; }
					if (abs(p[0] - er) > 1 || abs(p[1] - eg) > 1 || abs(p[2] - eb) > 1 || abs(p[3] - ea) > 1) {
						if (bad < 5)
							fprintf(stderr, "it %d (%d,%d): got %d %d %d %d want %d %d %d %d\n", it, x, y,
								p[0], p[1], p[2], p[3], er, eg, eb, ea);
						bad++;
					}
				}
		} else {
			glFinish();
		}
		if (!kwin || it == iters) {
			di(dpy, iy); di(dpy, iuv);
		}
	}
	double ms = (now() - t0) * 1000 / iters;
	printf("%s: %ld bad pixels; %.3f ms per frame (import Y+UV, 3 draws, finish)\n",
	       bad ? "FAIL" : "PASS", bad, ms);
	return bad ? 2 : 0;
}
