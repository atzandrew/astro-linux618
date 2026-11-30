/*
 * gpufill: raw GPU cost of compositor-like passes on panfrost, offscreen
 * (EGL on the render node via GBM, no display), so it runs next to KWin.
 * Each test draws full-screen quads into a W x H RGBA8 texture FBO,
 * sampling a source texture, and times N frames with glFinish.
 *   gpufill [W H [FRAMES [CARD]]]  default 1080 2340 60
 * With CARD (a KMS node, e.g. /dev/dri/card0) the target is a GBM surface
 * on that device with SCANOUT|RENDERING, as KWin's output buffers
 * (mediatek-drm allocates, panfrost renders through kmsro).
 * Tests: clear only; 1 textured quad (copy); 1 quad rotated 90 degrees
 * (KWin's landscape-on-portrait); 4 blended layers (wallpaper + 3 windows);
 * then the same quads sampling a client-style buffer: a linear GBM bo on
 * the render node imported as a dmabuf EGLImage (how KWin samples Wayland
 * clients' buffers).
 * astro-linux618 docs/frame-pacing.md.
 */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#include <drm_fourcc.h>
#include <gbm.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static double now(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec + t.tv_nsec / 1e9;
}

static GLuint shader(GLenum type, const char *src)
{
	GLuint s = glCreateShader(type);
	GLint ok;
	glShaderSource(s, 1, &src, NULL);
	glCompileShader(s);
	glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
	if (!ok) {
		char log[512];
		glGetShaderInfoLog(s, sizeof(log), NULL, log);
		fprintf(stderr, "shader: %s\n", log);
		exit(1);
	}
	return s;
}

static const char *vs =
	"#version 300 es\n"
	"in vec2 pos; uniform mat2 rot; out vec2 uv;\n"
	"void main() { uv = (rot * pos) * 0.5 + 0.5; gl_Position = vec4(pos, 0.0, 1.0); }\n";
static const char *fs_cm =
	"#version 300 es\nprecision highp float;\n"
	"in vec2 uv; uniform sampler2D tex; uniform float alpha; out vec4 o;\n"
	"vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }\n"
	"vec3 enc(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }\n"
	"void main() { vec3 c = lin(texture(tex, uv).rgb); c = mat3(0.9,0.05,0.05, 0.05,0.9,0.05, 0.05,0.05,0.9) * c; o = vec4(enc(c), alpha); }\n";
/* KWin 6.3 style: decode/encode picked by a uniform (PQ = 2, gamma22 = 3) */
static const char *fs_kw =
	"#version 300 es\nprecision highp float;\n"
	"in vec2 uv; uniform sampler2D tex; uniform float alpha; uniform int tf; out vec4 o;\n"
	"const float m1 = 0.1593017578125, m2 = 78.84375, c1 = 0.8359375, c2 = 18.8515625, c3 = 18.6875;\n"
	"vec3 dec(vec3 c) { if (tf == 2) { vec3 p = pow(max(c, 0.0), vec3(1.0 / m2));\n"
	"  return 10000.0 * pow(max(p - c1, 0.0) / (c2 - c3 * p), vec3(1.0 / m1)); }\n"
	"  else if (tf == 3) { return 0.01 + 199.99 * pow(max(c, 0.0), vec3(2.2)); } return c; }\n"
	"vec3 enc(vec3 c) { if (tf == 2) { vec3 l = pow(max(c, 0.0) / 10000.0, vec3(m1));\n"
	"  return pow((c1 + c2 * l) / (1.0 + c3 * l), vec3(m2)); }\n"
	"  else if (tf == 3) { return pow(max((c - 0.01) / 199.99, 0.0), vec3(1.0 / 2.2)); } return c; }\n"
	"void main() { vec3 c = dec(texture(tex, uv).rgb); c = mat3(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0) * c * 1.000001; o = vec4(enc(c), alpha); }\n";
/* the same with only the gamma22 path (what a real uniform branch executes) */
static const char *fs_g22 =
	"#version 300 es\nprecision highp float;\n"
	"in vec2 uv; uniform sampler2D tex; uniform float alpha; uniform int tf; out vec4 o;\n"
	"void main() { vec3 c = 0.01 + 199.99 * pow(max(texture(tex, uv).rgb, 0.0), vec3(2.2));\n"
	"  c = mat3(1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0) * c * 1.000001;\n"
	"  o = vec4(pow(max((c - 0.01) / 199.99, 0.0), vec3(1.0 / 2.2)), alpha); }\n";
/* KWin 6.3.6 src/opengl/colormanagement.glsl verbatim, used as KWin's
 * MapTexture|TransformColorspace fragment shader does (gamma22 in and out). */
static const char *fs_kwin_cm =
	"#version 300 es\nprecision highp float;\n"
	"const int sRGB_EOTF = 0;\n"
	"const int linear_EOTF = 1;\n"
	"const int PQ_EOTF = 2;\n"
	"const int gamma22_EOTF = 3;\n"
	"\n"
	"uniform mat4 colorimetryTransform;\n"
	"\n"
	"uniform int sourceNamedTransferFunction;\n"
	"/**\n"
	" * x: min luminance\n"
	" * y: max luminance - min luminance\n"
	" */\n"
	"uniform vec2 sourceTransferFunctionParams;\n"
	"\n"
	"uniform int destinationNamedTransferFunction;\n"
	"/**\n"
	" * x: min luminance\n"
	" * y: max luminance - min luminance\n"
	" */\n"
	"uniform vec2 destinationTransferFunctionParams;\n"
	"\n"
	"// in nits\n"
	"uniform float sourceReferenceLuminance;\n"
	"uniform float maxTonemappingLuminance;\n"
	"uniform float destinationReferenceLuminance;\n"
	"uniform float maxDestinationLuminance;\n"
	"\n"
	"uniform mat4 destinationToLMS;\n"
	"uniform mat4 lmsToDestination;\n"
	"\n"
	"vec3 linearToPq(vec3 linear) {\n"
	"    const float c1 = 0.8359375;\n"
	"    const float c2 = 18.8515625;\n"
	"    const float c3 = 18.6875;\n"
	"    const float m1 = 0.1593017578125;\n"
	"    const float m2 = 78.84375;\n"
	"    vec3 powed = pow(clamp(linear, vec3(0), vec3(1)), vec3(m1));\n"
	"    vec3 num = vec3(c1) + c2 * powed;\n"
	"    vec3 denum = vec3(1.0) + c3 * powed;\n"
	"    return pow(num / denum, vec3(m2));\n"
	"}\n"
	"vec3 pqToLinear(vec3 pq) {\n"
	"    const float c1 = 0.8359375;\n"
	"    const float c2 = 18.8515625;\n"
	"    const float c3 = 18.6875;\n"
	"    const float m1_inv = 1.0 / 0.1593017578125;\n"
	"    const float m2_inv = 1.0 / 78.84375;\n"
	"    vec3 powed = pow(clamp(pq, vec3(0.0), vec3(1.0)), vec3(m2_inv));\n"
	"    vec3 num = max(powed - c1, vec3(0.0));\n"
	"    vec3 den = c2 - c3 * powed;\n"
	"    return pow(num / den, vec3(m1_inv));\n"
	"}\n"
	"float singleLinearToPq(float linear) {\n"
	"    const float c1 = 0.8359375;\n"
	"    const float c2 = 18.8515625;\n"
	"    const float c3 = 18.6875;\n"
	"    const float m1 = 0.1593017578125;\n"
	"    const float m2 = 78.84375;\n"
	"    float powed = pow(clamp(linear, 0.0, 1.0), m1);\n"
	"    float num = c1 + c2 * powed;\n"
	"    float denum = 1.0 + c3 * powed;\n"
	"    return pow(num / denum, m2);\n"
	"}\n"
	"float singlePqToLinear(float pq) {\n"
	"    const float c1 = 0.8359375;\n"
	"    const float c2 = 18.8515625;\n"
	"    const float c3 = 18.6875;\n"
	"    const float m1_inv = 1.0 / 0.1593017578125;\n"
	"    const float m2_inv = 1.0 / 78.84375;\n"
	"    float powed = pow(clamp(pq, 0.0, 1.0), m2_inv);\n"
	"    float num = max(powed - c1, 0.0);\n"
	"    float den = c2 - c3 * powed;\n"
	"    return pow(num / den, m1_inv);\n"
	"}\n"
	"vec3 srgbToLinear(vec3 color) {\n"
	"    bvec3 isLow = lessThanEqual(color, vec3(0.04045));\n"
	"    vec3 loPart = color / 12.92;\n"
	"    vec3 hiPart = pow((color + 0.055) / 1.055, vec3(12.0 / 5.0));\n"
	"#if __VERSION__ >= 130\n"
	"    return mix(hiPart, loPart, isLow);\n"
	"#else\n"
	"    return mix(hiPart, loPart, vec3(isLow.r ? 1.0 : 0.0, isLow.g ? 1.0 : 0.0, isLow.b ? 1.0 : 0.0));\n"
	"#endif\n"
	"}\n"
	"\n"
	"vec3 linearToSrgb(vec3 color) {\n"
	"    bvec3 isLow = lessThanEqual(color, vec3(0.0031308));\n"
	"    vec3 loPart = color * 12.92;\n"
	"    vec3 hiPart = pow(color, vec3(5.0 / 12.0)) * 1.055 - 0.055;\n"
	"#if __VERSION__ >= 130\n"
	"    return mix(hiPart, loPart, isLow);\n"
	"#else\n"
	"    return mix(hiPart, loPart, vec3(isLow.r ? 1.0 : 0.0, isLow.g ? 1.0 : 0.0, isLow.b ? 1.0 : 0.0));\n"
	"#endif\n"
	"}\n"
	"\n"
	"const mat3 toICtCp = mat3(\n"
	"    0.5,  1.613769531250,   4.378173828125,\n"
	"    0.5, -3.323486328125, -4.245605468750,\n"
	"    0.0,  1.709716796875, -0.132568359375\n"
	");\n"
	"const mat3 fromICtCp = mat3(\n"
	"    1.0,               1.0,             1.0,\n"
	"    0.00860903703793, -0.008609037037,  0.56031335710680,\n"
	"    0.11102962500303, -0.111029625003, -0.32062717498732\n"
	");\n"
	"\n"
	"vec3 doTonemapping(vec3 color) {\n"
	"    if (maxTonemappingLuminance < maxDestinationLuminance * 1.01) {\n"
	"        // clipping is enough\n"
	"        return clamp(color.rgb, vec3(0.0), vec3(maxDestinationLuminance));\n"
	"    }\n"
	"\n"
	"    // first, convert to ICtCp, to properly split luminance and color\n"
	"    // intensity is PQ-encoded luminance\n"
	"    vec3 lms = (destinationToLMS * vec4(color, 1.0)).rgb;\n"
	"    vec3 lms_PQ = linearToPq(lms / 10000.0);\n"
	"    vec3 ICtCp = toICtCp * lms_PQ;\n"
	"    float luminance = singlePqToLinear(ICtCp.r) * 10000.0;\n"
	"\n"
	"    float inputRange = maxTonemappingLuminance / destinationReferenceLuminance;\n"
	"    float outputRange = maxDestinationLuminance / destinationReferenceLuminance;\n"
	"    // how much dynamic range we need to decently present the content\n"
	"    float minDecentRange = min(inputRange, 1.5);\n"
	"    // if the output doesn't provide enough HDR headroom for the tone mapper to do a good job, dim the image to create some\n"
	"    float referenceDimming = 1.0 / clamp(minDecentRange / outputRange, 1.0, minDecentRange);\n"
	"    float outputReferenceLuminance = destinationReferenceLuminance * referenceDimming;\n"
	"\n"
	"    // keep it linear up to the reference luminance\n"
	"    float low = min(luminance * referenceDimming, outputReferenceLuminance);\n"
	"    // and apply a nonlinear curve above, to reduce the luminance without completely removing differences\n"
	"    float relativeHighlight = clamp((luminance / destinationReferenceLuminance - 1.0) / (inputRange - 1.0), 0.0, 1.0);\n"
	"    const float e = 2.718281828459045;\n"
	"    float high = log(relativeHighlight * (e - 1.0) + 1.0) * (maxDestinationLuminance - outputReferenceLuminance);\n"
	"    luminance = low + high;\n"
	"\n"
	"    // last, convert back to rgb\n"
	"    ICtCp.r = singleLinearToPq(luminance / 10000.0);\n"
	"    return (lmsToDestination * vec4(pqToLinear(fromICtCp * ICtCp), 1.0)).rgb * 10000.0;\n"
	"}\n"
	"\n"
	"vec4 encodingToNits(vec4 color, int sourceTransferFunction, float luminanceOffset, float luminanceScale) {\n"
	"    if (sourceTransferFunction == sRGB_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = srgbToLinear(color.rgb) * luminanceScale + vec3(luminanceOffset);\n"
	"        color.rgb *= color.a;\n"
	"    } else if (sourceTransferFunction == linear_EOTF) {\n"
	"        color.rgb = color.rgb * luminanceScale + vec3(luminanceOffset);\n"
	"    } else if (sourceTransferFunction == PQ_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = pqToLinear(color.rgb) * luminanceScale + vec3(luminanceOffset);\n"
	"        color.rgb *= color.a;\n"
	"    } else if (sourceTransferFunction == gamma22_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = pow(max(color.rgb, vec3(0.0)), vec3(2.2)) * luminanceScale + vec3(luminanceOffset);\n"
	"        color.rgb *= color.a;\n"
	"    }\n"
	"    return color;\n"
	"}\n"
	"\n"
	"vec4 sourceEncodingToNitsInDestinationColorspace(vec4 color) {\n"
	"    color = encodingToNits(color, sourceNamedTransferFunction, sourceTransferFunctionParams.x, sourceTransferFunctionParams.y);\n"
	"    color.rgb = (colorimetryTransform * vec4(color.rgb, 1.0)).rgb;\n"
	"    return vec4(doTonemapping(color.rgb), color.a);\n"
	"}\n"
	"\n"
	"vec4 nitsToEncoding(vec4 color, int destinationTransferFunction, float luminanceOffset, float luminanceScale) {\n"
	"    if (destinationTransferFunction == sRGB_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = linearToSrgb((color.rgb - vec3(luminanceOffset)) / luminanceScale);\n"
	"        color.rgb *= color.a;\n"
	"    } else if (destinationTransferFunction == linear_EOTF) {\n"
	"        color.rgb = (color.rgb - vec3(luminanceOffset)) / luminanceScale;\n"
	"    } else if (destinationTransferFunction == PQ_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = linearToPq((color.rgb - vec3(luminanceOffset)) / luminanceScale);\n"
	"        color.rgb *= color.a;\n"
	"    } else if (destinationTransferFunction == gamma22_EOTF) {\n"
	"        color.rgb /= max(color.a, 0.001);\n"
	"        color.rgb = pow(max((color.rgb - vec3(luminanceOffset)) / luminanceScale, vec3(0.0)), vec3(1.0 / 2.2));\n"
	"        color.rgb *= color.a;\n"
	"    }\n"
	"    return color;\n"
	"}\n"
	"\n"
	"vec4 nitsToDestinationEncoding(vec4 color) {\n"
	"    return nitsToEncoding(color, destinationNamedTransferFunction, destinationTransferFunctionParams.x, destinationTransferFunctionParams.y);\n"
	"}\n"
	"in vec2 uv; uniform sampler2D tex; uniform float alpha; out vec4 o;\n"
	"void main() { vec4 c = texture(tex, uv); c = sourceEncodingToNitsInDestinationColorspace(c);\n"
	"  c = nitsToDestinationEncoding(c); o = vec4(c.rgb, alpha); }\n";
static const char *fs =
	"#version 300 es\nprecision mediump float;\n"
	"in vec2 uv; uniform sampler2D tex; uniform float alpha; out vec4 o;\n"
	"void main() { o = vec4(texture(tex, uv).rgb, alpha); }\n";

static unsigned gfmt_from_env(void)
{
	const char *f = getenv("GPUFILL_FMT");
	if (!f || !strcmp(f, "XR24")) return GBM_FORMAT_XRGB8888;
	if (!strcmp(f, "AR24")) return GBM_FORMAT_ARGB8888;
	if (!strcmp(f, "AB24")) return GBM_FORMAT_ABGR8888;
	if (!strcmp(f, "XB24")) return GBM_FORMAT_XBGR8888;
	return GBM_FORMAT_XRGB8888;
}
int main(int argc, char **argv)
{
	unsigned gfmt = gfmt_from_env();
	int W = argc > 2 ? atoi(argv[1]) : 1080, H = argc > 2 ? atoi(argv[2]) : 2340;
	int N = argc > 3 ? atoi(argv[3]) : 60;
	const char *card = argc > 4 ? argv[4] : NULL;
	int fd = open(card ? card : "/dev/dri/renderD128", O_RDWR);
	struct gbm_device *gbm = fd >= 0 ? gbm_create_device(fd) : NULL;
	if (!gbm) { perror("render node"); return 1; }
	PFNEGLGETPLATFORMDISPLAYEXTPROC gpd =
		(void *)eglGetProcAddress("eglGetPlatformDisplayEXT");
	EGLDisplay dpy = gpd(EGL_PLATFORM_GBM_KHR, gbm, NULL);
	EGLint maj, min;
	if (!eglInitialize(dpy, &maj, &min)) { fprintf(stderr, "eglInitialize\n"); return 1; }
	eglBindAPI(EGL_OPENGL_ES_API);
	EGLint cattr[] = { EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
			   EGL_SURFACE_TYPE, card ? EGL_WINDOW_BIT : EGL_PBUFFER_BIT,
			   EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8,
			   EGL_ALPHA_SIZE, 0, EGL_NONE };
	EGLConfig cfgs[64], cfg = NULL; EGLint n;
	eglChooseConfig(dpy, cattr, cfgs, 64, &n);
	for (int i = 0; i < n && card; i++) {
		EGLint id;
		eglGetConfigAttrib(dpy, cfgs[i], EGL_NATIVE_VISUAL_ID, &id);
		if (id == gfmt) { cfg = cfgs[i]; break; }
	}
	if (!cfg) cfg = cfgs[0];
	EGLint ctxa[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE };
	EGLContext ctx = eglCreateContext(dpy, cfg, EGL_NO_CONTEXT, ctxa);
	struct gbm_surface *gs = NULL;
	EGLSurface surf = EGL_NO_SURFACE;
	if (card) {
		gs = gbm_surface_create(gbm, W, H, gfmt,
					GBM_BO_USE_SCANOUT | GBM_BO_USE_RENDERING);
		if (!gs) { perror("gbm_surface_create"); return 1; }
		surf = eglCreateWindowSurface(dpy, cfg, (EGLNativeWindowType)gs, NULL);
		if (surf == EGL_NO_SURFACE) { fprintf(stderr, "window surface 0x%x\n", eglGetError()); return 1; }
	}
	if (!eglMakeCurrent(dpy, surf, surf, ctx)) {
		fprintf(stderr, "make current failed\n"); return 1;
	}
	printf("%s / %s, target %dx%d %s, %d frames per test\n",
	       glGetString(GL_RENDERER), glGetString(GL_VERSION), W, H,
	       card ? "GBM scanout surface" : "panfrost texture", N);

	/* target texture + FBO */
	GLuint dst, fbo, src;
	glGenTextures(1, &dst);
	glBindTexture(GL_TEXTURE_2D, dst);
	glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, W, H);
	glGenFramebuffers(1, &fbo);
	glBindFramebuffer(GL_FRAMEBUFFER, fbo);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, dst, 0);
	if (card)
		glBindFramebuffer(GL_FRAMEBUFFER, 0);	/* the GBM scanout surface */
	/* source: a landscape H x W image (the rotated desktop), noise */
	unsigned *pix = malloc((size_t)W * H * 4);
	for (size_t i = 0; i < (size_t)W * H; i++)
		pix[i] = (unsigned)rand() | 0xff000000u;
	glGenTextures(1, &src);
	glBindTexture(GL_TEXTURE_2D, src);
	glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, H, W);
	glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, H, W, GL_RGBA, GL_UNSIGNED_BYTE, pix);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);

	/* client-style source: linear GBM bo -> dmabuf -> EGLImage -> texture */
	GLuint img_tex = 0;
	{
		struct gbm_device *rg = gbm;
		int rfd = -1;
		if (card) {
			rfd = open("/dev/dri/renderD128", O_RDWR);
			rg = gbm_create_device(rfd);
		}
		uint64_t mod = DRM_FORMAT_MOD_LINEAR;
		struct gbm_bo *bo = gbm_bo_create_with_modifiers2(rg, H, W, GBM_FORMAT_ARGB8888,
								  &mod, 1, GBM_BO_USE_RENDERING);
		if (!bo) { perror("gbm_bo_create linear"); return 1; }
		int dfd = gbm_bo_get_fd(bo);
		EGLAttrib ia[] = {
			EGL_WIDTH, H, EGL_HEIGHT, W,
			EGL_LINUX_DRM_FOURCC_EXT, DRM_FORMAT_ARGB8888,
			EGL_DMA_BUF_PLANE0_FD_EXT, dfd,
			EGL_DMA_BUF_PLANE0_OFFSET_EXT, 0,
			EGL_DMA_BUF_PLANE0_PITCH_EXT, gbm_bo_get_stride(bo),
			EGL_DMA_BUF_PLANE0_MODIFIER_LO_EXT, (EGLAttrib)(mod & 0xffffffff),
			EGL_DMA_BUF_PLANE0_MODIFIER_HI_EXT, (EGLAttrib)(mod >> 32),
			EGL_NONE };
		EGLImage im = eglCreateImage(dpy, EGL_NO_CONTEXT, EGL_LINUX_DMA_BUF_EXT, NULL, ia);
		if (im == EGL_NO_IMAGE) { fprintf(stderr, "eglCreateImage 0x%x\n", eglGetError()); return 1; }
		PFNGLEGLIMAGETARGETTEXTURE2DOESPROC tgt =
			(void *)eglGetProcAddress("glEGLImageTargetTexture2DOES");
		glGenTextures(1, &img_tex);
		glBindTexture(GL_TEXTURE_2D, img_tex);
		tgt(GL_TEXTURE_2D, im);
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
		/* fill it once by rendering (as a GL client would) */
		GLuint f2; glGenFramebuffers(1, &f2);
		glBindFramebuffer(GL_FRAMEBUFFER, f2);
		glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, img_tex, 0);
		glClearColor(0.3f, 0.6f, 0.9f, 1); glClear(GL_COLOR_BUFFER_BIT); glFinish();
		glBindFramebuffer(GL_FRAMEBUFFER, card ? 0 : fbo);
		glBindTexture(GL_TEXTURE_2D, src);
	}

	GLuint p = glCreateProgram();
	glAttachShader(p, shader(GL_VERTEX_SHADER, vs));
	glAttachShader(p, shader(GL_FRAGMENT_SHADER, fs));
	glBindAttribLocation(p, 0, "pos");
	glLinkProgram(p);
	glUseProgram(p);
	GLint urot = glGetUniformLocation(p, "rot"), ualpha = glGetUniformLocation(p, "alpha");
	GLuint pc = glCreateProgram();
	glAttachShader(pc, shader(GL_VERTEX_SHADER, vs));
	glAttachShader(pc, shader(GL_FRAGMENT_SHADER, fs_cm));
	glBindAttribLocation(pc, 0, "pos");
	glLinkProgram(pc);
	GLint urotc = glGetUniformLocation(pc, "rot"), ualphac = glGetUniformLocation(pc, "alpha");
	GLuint pk = glCreateProgram(), pg = glCreateProgram();
	glAttachShader(pk, shader(GL_VERTEX_SHADER, vs)); glAttachShader(pk, shader(GL_FRAGMENT_SHADER, fs_kw));
	glAttachShader(pg, shader(GL_VERTEX_SHADER, vs)); glAttachShader(pg, shader(GL_FRAGMENT_SHADER, fs_g22));
	glBindAttribLocation(pk, 0, "pos"); glBindAttribLocation(pg, 0, "pos");
	glLinkProgram(pk); glLinkProgram(pg);
	glUseProgram(pk); glUniform1i(glGetUniformLocation(pk, "tf"), 3);
	glUseProgram(pg); glUniform1i(glGetUniformLocation(pg, "tf"), 3);
	GLuint pw = glCreateProgram();
	glAttachShader(pw, shader(GL_VERTEX_SHADER, vs)); glAttachShader(pw, shader(GL_FRAGMENT_SHADER, fs_kwin_cm));
	glBindAttribLocation(pw, 0, "pos"); glLinkProgram(pw); glUseProgram(pw);
	{	/* as KWin for an sRGB client on this output: gamma22 0.2-80 -> gamma22 0.01-200 */
		const float id[16] = { 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1 };
		glUniformMatrix4fv(glGetUniformLocation(pw, "colorimetryTransform"), 1, GL_FALSE, id);
		glUniformMatrix4fv(glGetUniformLocation(pw, "destinationToLMS"), 1, GL_FALSE, id);
		glUniformMatrix4fv(glGetUniformLocation(pw, "lmsToDestination"), 1, GL_FALSE, id);
		glUniform1i(glGetUniformLocation(pw, "sourceNamedTransferFunction"), 3);
		glUniform2f(glGetUniformLocation(pw, "sourceTransferFunctionParams"), 0.5f, 199.5f);
		glUniform1i(glGetUniformLocation(pw, "destinationNamedTransferFunction"), 3);
		glUniform2f(glGetUniformLocation(pw, "destinationTransferFunctionParams"), 0.01f, 199.99f);
		glUniform1f(glGetUniformLocation(pw, "sourceReferenceLuminance"), 200.0f);
		glUniform1f(glGetUniformLocation(pw, "maxTonemappingLuminance"), 200.0f);
		glUniform1f(glGetUniformLocation(pw, "destinationReferenceLuminance"), 200.0f);
		glUniform1f(glGetUniformLocation(pw, "maxDestinationLuminance"), 200.0f);
	}
	glUseProgram(p);
	/* full-size offscreen target for partial passes (blur-like) */
	GLuint off, offfbo;
	glGenTextures(1, &off);
	glBindTexture(GL_TEXTURE_2D, off);
	glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, W, H);
	glGenFramebuffers(1, &offfbo);
	glBindFramebuffer(GL_FRAMEBUFFER, offfbo);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, off, 0);
	glClear(GL_COLOR_BUFFER_BIT);
	glBindFramebuffer(GL_FRAMEBUFFER, card ? 0 : fbo);
	glBindTexture(GL_TEXTURE_2D, src);
	float quad[] = { -1, -1, 1, -1, -1, 1, 1, 1 };
	GLuint vbo, vao;
	glGenVertexArrays(1, &vao);
	glBindVertexArray(vao);
	glGenBuffers(1, &vbo);
	glBindBuffer(GL_ARRAY_BUFFER, vbo);
	glBufferData(GL_ARRAY_BUFFER, sizeof(quad), quad, GL_STATIC_DRAW);
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, 0);
	glEnableVertexAttribArray(0);
	GLuint svbo;
	{	/* a panel-like strip: bottom 150 rows, full width */
		float sy = -1.0f + 2.0f * 150 / H;
		float strip[] = { -1, -1, 1, -1, -1, sy, 1, sy };
		glGenBuffers(1, &svbo);
		glBindBuffer(GL_ARRAY_BUFFER, svbo);
		glBufferData(GL_ARRAY_BUFFER, sizeof(strip), strip, GL_STATIC_DRAW);
		glBindBuffer(GL_ARRAY_BUFFER, vbo);
	}
	glViewport(0, 0, W, H);
	const float ident[] = { 1, 0, 0, 1 }, rot90[] = { 0, 1, -1, 0 };

	struct { const char *name; int layers; const float *rot; int dmabuf; int cm; int partial; int blits; int scis; } t[] = {
		{ "clear only", 0, ident, 0, 0, 0 },
		{ "1 quad, same orientation", 1, ident, 0, 0, 0 },
		{ "1 quad, rotated 90", 1, rot90, 0, 0, 0 },
		{ "4 blended layers, rotated 90", 4, rot90, 0, 0, 0 },
		{ "dmabuf: 1 quad, rotated 90", 1, rot90, 1, 0, 0 },
		{ "dmabuf: 4 layers, rotated 90", 4, rot90, 1, 0, 0 },
		{ "colour transform: 4 layers", 4, rot90, 1, 1, 0 },
		{ "KWin-style uniform TF: 4 layers", 4, rot90, 1, 2, 0 },
		{ "gamma22 path only: 4 layers", 4, rot90, 1, 3, 0 },
		{ "KWin colormanagement.glsl: 4 lay", 4, rot90, 1, 4, 0 },
		{ "4 layers + 20 partial passes", 4, rot90, 1, 0, 20 },
		{ "4 layers + 2 blur-like reads", 4, rot90, 1, 0, 0, 2, 0 },
		{ "4 layers + 2 reads, scissored", 4, rot90, 1, 0, 0, 2, 1 },
		{ "1 layer + 2 blur-like reads", 1, rot90, 1, 0, 0, 2, 0 },
	};
	for (unsigned k = 0; k < sizeof(t) / sizeof(t[0]); k++) {
		glBindTexture(GL_TEXTURE_2D, t[k].dmabuf ? img_tex : src);
		GLuint prog = t[k].cm == 1 ? pc : t[k].cm == 2 ? pk : t[k].cm == 3 ? pg : t[k].cm == 4 ? pw : p;
		glUseProgram(prog);
		glUniformMatrix2fv(glGetUniformLocation(prog, "rot"), 1, GL_FALSE, t[k].rot);
		GLint ua = glGetUniformLocation(prog, "alpha");
		for (int warm = 0; warm < 2; warm++) {
			double t0 = now();
			for (int f = 0; f < (warm ? N : 5); f++) {
				glClearColor(0.1f, 0.2f, 0.3f, 1);
				glClear(GL_COLOR_BUFFER_BIT);
				for (int l = 0; l < t[k].layers; l++) {
					if (l) { glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA); }
					glUniform1f(ua, l ? 0.8f : 1.0f);
					glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
				}
				glDisable(GL_BLEND);
				/*
				 * Blur-like partial passes: a 400x200 scissored quad into
				 * the full-size offscreen target, no clear (contents kept),
				 * each pass sampled by the next; then back to the output.
				 */
				for (int pp = 0; pp < t[k].partial; pp++) {
					glBindFramebuffer(GL_FRAMEBUFFER, offfbo);
					glEnable(GL_SCISSOR_TEST);
					glScissor(100 + pp * 10, 100, 400, 200);
					glBindTexture(GL_TEXTURE_2D, pp ? off : img_tex);
					glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
					glDisable(GL_SCISSOR_TEST);
				}
				/*
				 * Blur/contrast-like: copy a panel strip out of the output
				 * (glBlitFramebuffer, as KWin's blitFromFramebuffer), then
				 * draw the strip back into the output (full viewport, strip
				 * geometry, as KWin; or with a scissor on the strip).
				 */
				for (int b = 0; b < t[k].blits; b++) {
					glBindFramebuffer(GL_READ_FRAMEBUFFER, card ? 0 : fbo);
					glBindFramebuffer(GL_DRAW_FRAMEBUFFER, offfbo);
					glBlitFramebuffer(0, 0, W, 150, 0, 0, W, 150, GL_COLOR_BUFFER_BIT, GL_NEAREST);
					glBindFramebuffer(GL_FRAMEBUFFER, card ? 0 : fbo);
					glBindTexture(GL_TEXTURE_2D, off);
					glBindBuffer(GL_ARRAY_BUFFER, svbo);
					glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, 0);
					if (t[k].scis) { glEnable(GL_SCISSOR_TEST); glScissor(0, 0, W, 150); }
					glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
					glDisable(GL_SCISSOR_TEST);
					glBindBuffer(GL_ARRAY_BUFFER, vbo);
					glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, 0);
					glBindTexture(GL_TEXTURE_2D, t[k].dmabuf ? img_tex : src);
				}
				if (t[k].partial) {
					glBindFramebuffer(GL_FRAMEBUFFER, card ? 0 : fbo);
					glBindTexture(GL_TEXTURE_2D, img_tex);
				}
				if (card) {
					struct gbm_bo *bo;
					eglSwapBuffers(dpy, surf);
					bo = gbm_surface_lock_front_buffer(gs);
					glFinish();
					gbm_surface_release_buffer(gs, bo);
				} else {
					glFinish();
				}
			}
			double ms = (now() - t0) * 1000 / N;
			if (warm)
				printf("%-32s %6.2f ms/frame  (%.0f Mpix/s written)\n", t[k].name, ms,
				       (double)W * H * (t[k].layers ? t[k].layers : 1) / ms / 1e3);
		}
	}
	return 0;
}
