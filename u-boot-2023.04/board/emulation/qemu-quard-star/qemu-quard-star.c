// SPDX-License-Identifier: GPL-2.0+

#include <common.h>
#include <dm.h>
#include <env.h>
#include <fdtdec.h>
#include <fdt_support.h>
#include <image.h>
#include <log.h>
#include <init.h>

DECLARE_GLOBAL_DATA_PTR;

int board_init(void)
{
    return 0;
}

int board_late_init(void)
{
    return 0;
}

phys_size_t get_effective_memsize(void)
{
    /* Keep relocation below the protected top 8 MiB of the 1 GiB board. */
    return min_t(phys_size_t, gd->ram_size, 0xbf800000 - gd->ram_base);
}
void *board_fdt_blob_setup(int *err)
{
    *err = 0;
    return (void *)(ulong)gd->arch.firmware_fdt_addr;
}

int ft_board_setup(void *blob, struct bd_info *bd)
{
    /* Linux must not allocate its early page tables in protected Domain RAM. */
    return fdt_fixup_memory(blob, gd->ram_base, get_effective_memsize());
}
