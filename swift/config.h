/* Hand-written stand-in for the config.h that Meson generates.
   Used only by Package.swift; Meson builds ignore this file.
   Keep THORVG_VERSION_STRING in step with the version in meson.build. */
#pragma once
#define THORVG_VERSION_STRING "1.2.0"
#define THORVG_CPU_ENGINE_SUPPORT 1
#define THORVG_THREAD_SUPPORT 1
#define THORVG_PARTIAL_RENDER_SUPPORT 1
#define THORVG_FILE_IO_SUPPORT 1
#define THORVG_SVG_LOADER_SUPPORT 1
#define THORVG_LOTTIE_LOADER_SUPPORT 1
#define THORVG_SFNT_LOADER_SUPPORT 1
#define THORVG_TTF_LOADER_SUPPORT 1
/* Each image loader needs its src/modules/<format>/static folder in Package.swift. */
#define THORVG_PNG_LOADER_SUPPORT 1
#define THORVG_JPG_LOADER_SUPPORT 1
#define THORVG_WEBP_LOADER_SUPPORT 1
#define THORVG_CAPI_BINDING_SUPPORT 1
#if defined(__aarch64__) || defined(__arm64__)
  #define THORVG_NEON_SUPPORT 1
#endif
