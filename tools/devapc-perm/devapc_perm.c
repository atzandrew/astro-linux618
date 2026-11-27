// SPDX-License-Identifier: GPL-2.0
/*
 * Test tool (video V1, docs/video-stock.md): read-only DEVAPC permission
 * query through the vendor ATF (MTK_SIP_KERNEL_DAPC_PERM_GET, as the vendor
 * devapc-mtk-multi-ao.c debugfs does). Prints the 2-bit permission of each
 * VDECSYS / VENCSYS infra slave (slave_type 0, sys_index 1, ctrl 84-96) for
 * domains 0-15: 0 = no protection, 1 = secure RW only, 2 = secure RW /
 * non-secure R, 3 = forbidden. Loads, prints, refuses to stay loaded.
 */
#include <linux/arm-smccc.h>
#include <linux/module.h>

#define MTK_SIP_KERNEL_DAPC_PERM_GET	0xC200026B
#define DEAD				0xdeadbeaf

static int __init devapc_perm_init(void)
{
	struct arm_smccc_res res;
	int ctrl, dom;
	char line[64];

	for (ctrl = 84; ctrl <= 96; ctrl++) {
		int n = 0;

		for (dom = 0; dom < 16; dom++) {
			arm_smccc_smc(MTK_SIP_KERNEL_DAPC_PERM_GET, 0, 1, dom, ctrl,
				      0, 0, 0, &res);
			if (res.a0 == DEAD)
				n += scnprintf(line + n, sizeof(line) - n, " X");
			else
				n += scnprintf(line + n, sizeof(line) - n, " %lu",
					       (res.a0 >> ((ctrl % 16) * 2)) & 3);
		}
		pr_info("devapc_perm: infra ctrl %d (%s) dom0-15:%s\n", ctrl,
			ctrl <= 91 ? "VDECSYS" : "VENCSYS", line);
	}
	return -EAGAIN;
}
module_init(devapc_perm_init);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Astro test: DEVAPC permission read-out (vendor ATF SIP)");
