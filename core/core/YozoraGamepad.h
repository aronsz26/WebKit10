#pragma once

#include "yozora_core.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float axes[4];
    float buttons[17];
} yozora_gamepad;

/* installed before the first page, called on the core thread */
void yozora_set_gamepad_reader(int (*reader)(const yozora_core *, yozora_gamepad *));

#ifdef __cplusplus
}
namespace WebCore { class LocalFrame; class DOMWrapperWorld; }
void yozora_install_gamepad(WebCore::LocalFrame&, WebCore::DOMWrapperWorld&);
#endif
