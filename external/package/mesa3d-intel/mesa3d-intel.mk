################################################################################
#
# mesa3d-intel: Mesa's Intel drivers crocus (gen4-7) and iris (gen8+:
# Broadwell .. Arc, Lunar Lake) without OpenCL on the target.
#
# Mesa 26 compiles a few Intel helper shaders from OpenCL C at build time
# (src/intel/shaders). With -Dmesa-clc=system those are compiled by mesa_clc
# and vtn_bindgen2 from host-mesa3d, so the target needs neither libclc nor
# clang. Buildroot's own iris option instead selects OpenCL for the target
# (clang + libclc, >100 MB), so iris is added here, not through
# BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_IRIS. Not a package: it only adjusts
# mesa3d, and is included after package/mesa3d/mesa3d.mk.
#
################################################################################

ifeq ($(BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_CROCUS):$(BR2_PACKAGE_MESA3D_NEEDS_PRECOMP_COMPILER),y:)
# MESA3D_CONF_OPTS is expanded when mesa3d is configured, so both additions
# below still reach -Dgallium-drivers.
MESA3D_GALLIUM_DRIVERS-y += iris
MESA3D_CONF_OPTS += -Dmesa-clc=system -Dprecomp-compiler=system
# mesa3d's make prerequisites are fixed when its package is evaluated, so
# add the ordering on its configure step directly. The dependency list
# itself is read when the step runs: adding host-mesa3d to it also puts
# mesa_clc into mesa3d's own host directory with BR2_PER_PACKAGE_DIRECTORIES.
$(MESA3D_TARGET_CONFIGURE): | host-mesa3d
MESA3D_DEPENDENCIES += host-mesa3d
endif
