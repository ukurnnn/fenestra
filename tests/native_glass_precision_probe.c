/* Manual offscreen precision regression: no main compositor or user assets. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define W 512
#define H 256
static void fail(const char *s) {
  fprintf(stderr, "%s: egl=%x gl=%x\n", s, eglGetError(), glGetError());
  exit(1);
}
static GLuint sh(GLenum type, const char *s) {
  GLuint h = glCreateShader(type);
  glShaderSource(h, 1, &s, NULL);
  glCompileShader(h);
  GLint ok;
  glGetShaderiv(h, GL_COMPILE_STATUS, &ok);
  if (!ok) {
    char b[8192];
    glGetShaderInfoLog(h, sizeof b, NULL, b);
    fprintf(stderr, "%s\n", b);
    exit(1);
  }
  return h;
}
static char *readf(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f)
    exit(1);
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  rewind(f);
  char *s = malloc(n + 1);
  fread(s, 1, n, f);
  s[n] = 0;
  fclose(f);
  return s;
}
static GLuint prog(const char *frag) {
  const char *vert =
      "#version 100\nattribute vec2 vert; varying vec2 v_coords;void "
      "main(){v_coords=vert;gl_Position=vec4(vert*2.0-1.0,0.0,1.0);}";
  GLuint p = glCreateProgram();
  glAttachShader(p, sh(GL_VERTEX_SHADER, vert));
  glAttachShader(p, sh(GL_FRAGMENT_SHADER, frag));
  glBindAttribLocation(p, 0, "vert");
  glLinkProgram(p);
  GLint ok;
  glGetProgramiv(p, GL_LINK_STATUS, &ok);
  if (!ok) {
    char b[8192];
    glGetProgramInfoLog(p, sizeof b, NULL, b);
    fprintf(stderr, "%s\n", b);
    exit(1);
  }
  return p;
}
static GLuint tex(int w, int h, GLenum internal, const unsigned char *data) {
  GLuint t;
  glGenTextures(1, &t);
  glBindTexture(GL_TEXTURE_2D, t);
  glTexImage2D(GL_TEXTURE_2D, 0, internal, w, h, 0, GL_RGBA,
               internal == GL_RGBA16F    ? GL_HALF_FLOAT
               : internal == GL_RGB10_A2 ? GL_UNSIGNED_INT_2_10_10_10_REV
                                         : GL_UNSIGNED_BYTE,
               data);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  if (glGetError())
    fail("alloc texture");
  return t;
}
static void render(GLuint p, GLuint src, GLuint dst, int w, int h, float hx,
                   float hy, float noise) {
  GLuint f;
  glGenFramebuffers(1, &f);
  glBindFramebuffer(GL_FRAMEBUFFER, f);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                         dst, 0);
  if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
    fail("FBO complete");
  glViewport(0, 0, w, h);
  glUseProgram(p);
  glActiveTexture(GL_TEXTURE0);
  glBindTexture(GL_TEXTURE_2D, src);
  glUniform1i(glGetUniformLocation(p, "tex"), 0);
  glUniform2f(glGetUniformLocation(p, "half_pixel"), hx, hy);
  glUniform1f(glGetUniformLocation(p, "offset"), 0.1);
  glUniform1f(glGetUniformLocation(p, "noise"), noise);
  glUniform1f(glGetUniformLocation(p, "saturation"), 1.0);
  glUniform4f(glGetUniformLocation(p, "bg_color"), 0, 0, 0, 0);
  const GLfloat vertices[] = {0, 0, 0, 1, 1, 1, 0, 0, 1, 1, 1, 0};
  glBindBuffer(GL_ARRAY_BUFFER, 0);
  glEnableVertexAttribArray(0);
  glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, vertices);
  glDrawArrays(GL_TRIANGLES, 0, 6);
  glFinish();
  if (glGetError())
    fail("draw");
  glDeleteFramebuffers(1, &f);
}
static void out(GLuint t, const char *path) {
  GLuint f;
  glGenFramebuffers(1, &f);
  glBindFramebuffer(GL_FRAMEBUFFER, f);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t,
                         0);
  uint8_t *b = malloc(W * H * 4);
  glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_INT_2_10_10_10_REV, b);
  if (glGetError())
    fail("read");
  FILE *o = fopen(path, "wb");
  if (!o)
    fail("output open");
  fwrite(b, 1, W * H * 4, o);
  fclose(o);
  free(b);
  glDeleteFramebuffers(1, &f);
}
int main(int argc, char **argv) {
  if (argc != 6) {
    fprintf(stderr,
            "usage: %s DOWN.frag UP.frag POST.frag input.rgba output-dir\n",
            argv[0]);
    return 2;
  }
  EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA,
                                       EGL_DEFAULT_DISPLAY, NULL);
  if (d == EGL_NO_DISPLAY || !eglInitialize(d, NULL, NULL))
    fail("init");
  eglBindAPI(EGL_OPENGL_ES_API);
  const EGLint ca[] = {EGL_RENDERABLE_TYPE,
                       EGL_OPENGL_ES3_BIT,
                       EGL_SURFACE_TYPE,
                       EGL_PBUFFER_BIT,
                       EGL_RED_SIZE,
                       8,
                       EGL_GREEN_SIZE,
                       8,
                       EGL_BLUE_SIZE,
                       8,
                       EGL_ALPHA_SIZE,
                       8,
                       EGL_NONE};
  EGLConfig cfg;
  EGLint n;
  if (!eglChooseConfig(d, ca, &cfg, 1, &n) || n < 1)
    fail("config");
  const EGLint attr[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
  EGLContext c = eglCreateContext(d, cfg, EGL_NO_CONTEXT, attr);
  if (c == EGL_NO_CONTEXT ||
      !eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, c))
    fail("ctx");
  printf("GL renderer %s, dither default %d\n", glGetString(GL_RENDERER),
         glIsEnabled(GL_DITHER));
  glDisable(GL_BLEND);
  glDisable(GL_SCISSOR_TEST);
  GLuint dp = prog(readf(argv[1])), up = prog(readf(argv[2]));
  char *post = readf(argv[3]);
  size_t l = strlen(post) + 256;
  char *fs = malloc(l);
  snprintf(fs, l,
           "#version 100\nprecision highp float;varying vec2 v_coords;uniform "
           "sampler2D tex;\n%s\nvoid "
           "main(){gl_FragColor=postprocess(texture2D(tex,v_coords));}",
           post);
  GLuint pp = prog(fs);
  unsigned char *src = malloc(W * H * 4);
  FILE *f = fopen(argv[4], "rb");
  if (!f)
    fail("input open");
  if (fread(src, 1, W * H * 4, f) != W * H * 4)
    fail("input");
  fclose(f);
  GLuint input = tex(W, H, GL_RGBA8, src), final = tex(W, H, GL_RGB10_A2, NULL);
  for (int fmt = 0; fmt < 2; fmt++) {
    GLuint ts[4];
    for (int i = 0; i < 4; i++)
      ts[i] = tex(W >> i, H >> i, fmt ? GL_RGBA16F : GL_RGBA8, NULL);
    for (int dith = 0; dith < 2; dith++) {
      if (dith)
        glEnable(GL_DITHER);
      else
        glDisable(GL_DITHER);
      for (int i = 1; i <= 3; i++)
        render(dp, i == 1 ? input : ts[i - 1], ts[i], W >> i, H >> i,
               0.5f / (W >> i), 0.5f / (H >> i), 0);
      for (int i = 2; i >= 0; i--)
        render(up, ts[i + 1], ts[i], W >> i, H >> i, 0.5f / (W >> (i + 1)),
               0.5f / (H >> (i + 1)), 0);
      for (int ns = 0; ns < 2; ns++) {
        render(pp, ts[0], final, W, H, 0, 0, ns ? .02f : 0);
        char path[256];
        snprintf(path, sizeof path, "%s/ten-%s-%s-%s.raw", argv[5],
                 fmt ? "fp16" : "u8", dith ? "dither" : "no-dither",
                 ns ? "noise" : "clear");
        out(final, path);
      }
    }
    glDeleteTextures(4, ts);
  }
  return 0;
}
