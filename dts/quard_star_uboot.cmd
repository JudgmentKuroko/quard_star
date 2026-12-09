load virtio 0:1 ${kernel_addr_r} /Image
load virtio 0:1 ${fdt_addr_r} /quard_star.dtb
booti ${kernel_addr_r} - ${fdt_addr_r}