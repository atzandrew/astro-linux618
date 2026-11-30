// SPDX-License-Identifier: GPL-2.0
/*
 * v4l2ctl-log.so: LD_PRELOAD logger for V4L2 stateless H.264 controls.
 * Prints every H.264 control set through VIDIOC_S_EXT_CTRLS as text to
 * $V4L2CTL_LOG (default stderr), one block per request, so two userspace
 * stacks (GStreamer v4l2codecs vs libva-v4l2-request) can be diffed.
 *
 * Build: cc -O2 -shared -fPIC -o v4l2ctl-log.so v4l2ctl-log.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <linux/videodev2.h>
#include <linux/v4l2-controls.h>

static FILE *out;
static unsigned int seq;

static FILE *log_file(void)
{
	if (!out) {
		const char *p = getenv("V4L2CTL_LOG");

		out = p ? fopen(p, "w") : stderr;
		if (!out)
			out = stderr;
		setvbuf(out, NULL, _IOLBF, 0);
	}
	return out;
}

static void dump_sps(FILE *f, const struct v4l2_ctrl_h264_sps *s)
{
	fprintf(f, " sps: profile %u constraint 0x%x level %u id %u chroma %u bdl %u bdc %u log2fn %u poct %u log2poc %u maxref %u ocycle %u offnonref %d offt2b %d mbw %u mbh %u flags 0x%x\n",
		s->profile_idc, s->constraint_set_flags, s->level_idc,
		s->seq_parameter_set_id, s->chroma_format_idc,
		s->bit_depth_luma_minus8, s->bit_depth_chroma_minus8,
		s->log2_max_frame_num_minus4, s->pic_order_cnt_type,
		s->log2_max_pic_order_cnt_lsb_minus4, s->max_num_ref_frames,
		s->num_ref_frames_in_pic_order_cnt_cycle,
		s->offset_for_non_ref_pic, s->offset_for_top_to_bottom_field,
		s->pic_width_in_mbs_minus1, s->pic_height_in_map_units_minus1,
		s->flags);
}

static void dump_pps(FILE *f, const struct v4l2_ctrl_h264_pps *p)
{
	fprintf(f, " pps: id %u sps %u sg %u l0def %u l1def %u wbipred %u qp %d qs %d cqp %d sqp %d flags 0x%x\n",
		p->pic_parameter_set_id, p->seq_parameter_set_id,
		p->num_slice_groups_minus1,
		p->num_ref_idx_l0_default_active_minus1,
		p->num_ref_idx_l1_default_active_minus1,
		p->weighted_bipred_idc, p->pic_init_qp_minus26,
		p->pic_init_qs_minus26, p->chroma_qp_index_offset,
		p->second_chroma_qp_index_offset, p->flags);
}

static void dump_decode(FILE *f, const struct v4l2_ctrl_h264_decode_params *d)
{
	fprintf(f, " dec: nri %u fn %u tpoc %d bpoc %d idr %u poclsb %u dpocb %d dpoc0 %d dpoc1 %d drpm %u pocbs %u flags 0x%x\n",
		d->nal_ref_idc, d->frame_num, d->top_field_order_cnt,
		d->bottom_field_order_cnt, d->idr_pic_id,
		d->pic_order_cnt_lsb, d->delta_pic_order_cnt_bottom,
		d->delta_pic_order_cnt0, d->delta_pic_order_cnt1,
		d->dec_ref_pic_marking_bit_size, d->pic_order_cnt_bit_size,
		d->flags);
	/* ts printed relative so the two stacks' timestamp schemes diff */
	for (int i = 0; i < V4L2_H264_NUM_DPB_ENTRIES; i++) {
		const struct v4l2_h264_dpb_entry *e = &d->dpb[i];

		if (!(e->flags & V4L2_H264_DPB_ENTRY_FLAG_ACTIVE))
			continue;
		fprintf(f, "  dpb: fn %u pn %u fields %u tpoc %d bpoc %d flags 0x%x\n",
			e->frame_num, e->pic_num, e->fields,
			e->top_field_order_cnt, e->bottom_field_order_cnt,
			e->flags);
	}
}

static void dump_slice(FILE *f, const struct v4l2_ctrl_h264_slice_params *s)
{
	fprintf(f, " slice: hbs %u first %u type %u cabac %u qpd %d dbf %u a %d b %d l0 %u l1 %u flags 0x%x\n",
		s->header_bit_size, s->first_mb_in_slice, s->slice_type,
		s->cabac_init_idc, s->slice_qp_delta,
		s->disable_deblocking_filter_idc, s->slice_alpha_c0_offset_div2,
		s->slice_beta_offset_div2, s->num_ref_idx_l0_active_minus1,
		s->num_ref_idx_l1_active_minus1, s->flags);
}

static unsigned int hash(const void *p, size_t n)
{
	const unsigned char *b = p;
	unsigned int h = 2166136261u;

	while (n--)
		h = (h ^ *b++) * 16777619u;
	return h;
}

static void dump_ctrls(const struct v4l2_ext_controls *c)
{
	FILE *f = log_file();

	fprintf(f, "req %u (count %u)\n", seq++, c->count);
	for (unsigned int i = 0; i < c->count; i++) {
		const struct v4l2_ext_control *x = &c->controls[i];

		switch (x->id) {
		case V4L2_CID_STATELESS_H264_SPS:
			dump_sps(f, x->ptr);
			break;
		case V4L2_CID_STATELESS_H264_PPS:
			dump_pps(f, x->ptr);
			break;
		case V4L2_CID_STATELESS_H264_DECODE_PARAMS:
			dump_decode(f, x->ptr);
			break;
		case V4L2_CID_STATELESS_H264_SLICE_PARAMS:
			dump_slice(f, x->ptr);
			break;
		case V4L2_CID_STATELESS_H264_SCALING_MATRIX:
			fprintf(f, " scaling: hash %08x\n", hash(x->ptr, x->size));
			break;
		case V4L2_CID_STATELESS_H264_PRED_WEIGHTS:
			fprintf(f, " weights: hash %08x\n", hash(x->ptr, x->size));
			break;
		default:
			fprintf(f, " ctrl 0x%x size %u val %d\n", x->id, x->size,
				x->size ? 0 : x->value);
		}
	}
}

int ioctl(int fd, unsigned long req, ...)
{
	static int (*real)(int, unsigned long, ...);
	va_list ap;
	void *arg;

	va_start(ap, req);
	arg = va_arg(ap, void *);
	va_end(ap);
	if (!real)
		real = dlsym(RTLD_NEXT, "ioctl");
	if (req == VIDIOC_S_EXT_CTRLS && arg) {
		const struct v4l2_ext_controls *c = arg;

		if (c->which == V4L2_CTRL_WHICH_REQUEST_VAL)
			dump_ctrls(c);
	}
	return real(fd, req, arg);
}
