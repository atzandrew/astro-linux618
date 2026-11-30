/* SPDX-License-Identifier: GPL-2.0 */
/*
 * Astro backport of mainline v7.4-rc5 panfrost to our 6.18 tree: the 7.x
 * typed allocation helpers on the 6.18 allocators (forced in by the Makefile).
 */
#ifndef PANFROST_COMPAT_H
#define PANFROST_COMPAT_H

#include <linux/slab.h>
#include <linux/device.h>

#define __pf_gfp_(dummy, gfp, ...)	(gfp)
#define __pf_gfp(...)			__pf_gfp_(0, ##__VA_ARGS__, GFP_KERNEL)

#ifndef kzalloc_obj
#define kzalloc_obj(var, ...)		kzalloc(sizeof(var), __pf_gfp(__VA_ARGS__))
#endif
#ifndef kvmalloc_objs
#define kvmalloc_objs(var, n, ...)	kvmalloc_array((n), sizeof(var), __pf_gfp(__VA_ARGS__))
#endif
#ifndef devm_kzalloc_obj
#define devm_kzalloc_obj(dev, var, ...)	devm_kzalloc((dev), sizeof(var), __pf_gfp(__VA_ARGS__))
#endif
#ifndef devm_kzalloc_objs
#define devm_kzalloc_objs(dev, var, n, ...) devm_kcalloc((dev), (n), sizeof(var), __pf_gfp(__VA_ARGS__))
#endif

#endif
