#!/bin/bash

set -euxo pipefail

die() {
    printf '%s\n' "$1" >&2
    exit 1
}

output_kind="${LFS_OUTPUT:-app}"
source_root="${SRC_DIR}/lfs_src"
vcpkg_root="${SRC_DIR}/vcpkg_src"
cuda_arch_list="${LFS_CUDA_ARCH_LIST:-7.5;8.6;8.9;9.0;10.0;10.3;11.0;12.0+PTX}"
vcpkg_install_root="${SRC_DIR}/vcpkg_installed"
vcpkg_triplet="x64-linux-static-release"
vcpkg_prefix="${vcpkg_install_root}/${vcpkg_triplet}"
packaged_vcpkg_root="${PREFIX}/opt/lfs-vcpkg"

case "${output_kind}" in
    vcpkg|app|python)
        ;;
    *)
        die "Unsupported LFS_OUTPUT value: ${output_kind}"
        ;;
esac

if [[ "${output_kind}" == "vcpkg" ]]; then
    chmod +x "${vcpkg_root}/bootstrap-vcpkg.sh"
    "${vcpkg_root}/bootstrap-vcpkg.sh" -disableMetrics

    triplet_dir="${SRC_DIR}/vcpkg-triplets"
    triplet_file="${triplet_dir}/${vcpkg_triplet}.cmake"
    mkdir -p "${triplet_dir}"
    printf '%s\n' \
        'set(VCPKG_TARGET_ARCHITECTURE x64)' \
        'set(VCPKG_CMAKE_SYSTEM_NAME Linux)' \
        'set(VCPKG_LIBRARY_LINKAGE static)' \
        'set(VCPKG_CRT_LINKAGE dynamic)' \
        'set(VCPKG_BUILD_TYPE release)' \
        > "${triplet_file}"

    "${vcpkg_root}/vcpkg" install \
        --clean-after-build \
        --overlay-triplets="${triplet_dir}" \
        --x-buildtrees-root="${SRC_DIR}/vcpkg-buildtrees" \
        --x-install-root="${vcpkg_install_root}" \
        --x-packages-root="${SRC_DIR}/vcpkg-packages" \
        --triplet "${vcpkg_triplet}" \
        args \
        'imgui[docking-experimental]' \
        implot \
        'rmlui[svg]' \
        lunasvg

    mkdir -p "${packaged_vcpkg_root}"
    cp -a "${vcpkg_prefix}/." "${packaged_vcpkg_root}/"
    rm -rf "${packaged_vcpkg_root}/tools"

    if [[ ! -f "${packaged_vcpkg_root}/share/imgui-backends/imgui_impl_sdl3.cpp" ]]; then
        die "Expected packaged imgui backend sources under ${packaged_vcpkg_root}/share/imgui-backends."
    fi
    exit 0
fi

if [[ ! -f "${source_root}/CMakeLists.txt" ]]; then
    die "Could not find LichtFeld-Studio source root at ${source_root}"
fi

if [[ ! -f "${source_root}/external/libvterm/include/vterm.h" ]]; then
    die "libvterm sources are missing from ${source_root}/external/libvterm."
fi

build_dir="${SRC_DIR}/build-${output_kind}"
torch_cuda_arch_list=""
cmake_cuda_architectures=""

IFS=';' read -r -a cuda_arch_entries <<< "${cuda_arch_list}"
for entry in "${cuda_arch_entries[@]}"; do
    [[ -z "${entry}" ]] && continue
    if [[ "${entry}" == *+PTX ]]; then
        base_arch="${entry%+PTX}"
        arch_digits="${base_arch//./}"
        if [[ ! "${arch_digits}" =~ ^[0-9]+$ ]]; then
            die "Invalid CUDA arch entry: ${entry}"
        fi
        torch_cuda_arch_list+="${base_arch}+PTX;"
        cmake_cuda_architectures+="${arch_digits}-real;${arch_digits}-virtual;"
    else
        arch_digits="${entry//./}"
        if [[ ! "${arch_digits}" =~ ^[0-9]+$ ]]; then
            die "Invalid CUDA arch entry: ${entry}"
        fi
        torch_cuda_arch_list+="${entry};"
        cmake_cuda_architectures+="${arch_digits}-real;"
    fi
done

torch_cuda_arch_list="${torch_cuda_arch_list%;}"
cmake_cuda_architectures="${cmake_cuda_architectures%;}"

if [[ ";${torch_cuda_arch_list};" == *";11.0;"* || ";${torch_cuda_arch_list};" == *";11.0+PTX;"* ]]; then
    die "CUDA arch 11.0 is not accepted by nvcc 12.9 in this environment. Remove 11.0 from cuda_arch_list."
fi

if [[ ! -d "${packaged_vcpkg_root}/share/imgui" ]]; then
    die "Expected packaged vcpkg fallback deps at ${packaged_vcpkg_root}."
fi

if ! nanobind_cmake_dir="$("${PYTHON}" -m nanobind --cmake_dir)"; then
    die "Could not resolve nanobind CMake package directory from ${PYTHON}."
fi

if [[ ! -d "${nanobind_cmake_dir}" ]]; then
    die "Resolved nanobind CMake directory does not exist: ${nanobind_cmake_dir}."
fi

cmake_args=(
    -S "${source_root}"
    -B "${build_dir}"
    -G Ninja
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX="${PREFIX}"
    -DCMAKE_INSTALL_LIBDIR=lib
    -DCMAKE_INSTALL_BINDIR=bin
    -DCMAKE_PREFIX_PATH="${PREFIX}"
    -DPython_EXECUTABLE="${PYTHON}"
    -DPython_ROOT_DIR="${PREFIX}"
    -Dnanobind_DIR="${nanobind_cmake_dir}"
    -DBUILD_PYTHON_STUBS=OFF
    -DCUDA_DEVICE_DEBUG=OFF
    -DOpenGL_GL_PREFERENCE=GLVND
    -DLFS_VCPKG_ROOT="${packaged_vcpkg_root}"
    -DLFS_IMGUI_BACKEND_SOURCE_DIR="${packaged_vcpkg_root}/share/imgui-backends"
    -DLFS_ENABLE_NATIVE_CPU_OPTIMIZATIONS="${LFS_ENABLE_NATIVE_CPU_OPTIMIZATIONS:-OFF}"
    -DLFS_ENABLE_AVX2="${LFS_ENABLE_AVX2:-OFF}"
    -DBUILD_NVJPEG_EXT="${LFS_BUILD_NVJPEG_EXT:-ON}"
    -DBUILD_NVJPEG2K_EXT="${LFS_BUILD_NVJPEG2K_EXT:-ON}"
    -DBUILD_NVTIFF_EXT="${LFS_BUILD_NVTIFF_EXT:-ON}"
    -DWITH_DYNAMIC_NVJPEG=ON
    -DWITH_DYNAMIC_NVJPEG2K=ON
    -DWITH_DYNAMIC_NVTIFF=ON
    -DBUILD_CUDA_PTX_ONLY=OFF
    -DLFS_MANUAL_TORCH_CUDA_ARCH_LIST="${torch_cuda_arch_list}"
    -DLFS_MANUAL_CMAKE_CUDA_ARCHITECTURES="${cmake_cuda_architectures}"
)

if [[ -n "${CMAKE_ARGS:-}" ]]; then
    # shellcheck disable=SC2206
    extra_cmake_args=( ${CMAKE_ARGS} )
    cmake_args=("${cmake_args[@]}" "${extra_cmake_args[@]}")
fi

cmake "${cmake_args[@]}"
cmake --build "${build_dir}" --parallel "${CPU_COUNT:-1}"
cmake --install "${build_dir}"

case "${output_kind}" in
    app)
        rm -f "${PREFIX}/lib"/liblfs_*.a
        rm -rf "${PREFIX}/include/io"
        rm -rf "${PREFIX}/include/rendering"
        rm -rf "${PREFIX}/include/visualizer"
        rm -rf "${PREFIX}/share/doc/LichtFeld-Studio"
        rm -f "${PREFIX}"/lib/libRmlUi*.a
        ;;
    python)
        module_dir="${PREFIX}/lib/python"
        site_packages_dir="${SP_DIR:-${PREFIX}/lib/python${PY_VER}/site-packages}"
        mkdir -p "${site_packages_dir}"

        shopt -s nullglob
        for module in "${module_dir}"/lichtfeld*.so "${module_dir}"/lichtfeld*.pyd; do
            module_name="$(basename "${module}")"
            ln -sf "../../python/${module_name}" "${site_packages_dir}/${module_name}"
        done
        shopt -u nullglob

        if [[ -d "${module_dir}/lichtfeld" ]]; then
            ln -sfn ../../python/lichtfeld "${site_packages_dir}/lichtfeld"
        fi
        if [[ -d "${module_dir}/lfs_plugins" ]]; then
            ln -sfn ../../python/lfs_plugins "${site_packages_dir}/lfs_plugins"
        fi
        if [[ -f "${module_dir}/_lfs_panel_contract.py" ]]; then
            ln -sf ../../python/_lfs_panel_contract.py "${site_packages_dir}/_lfs_panel_contract.py"
        fi

        rm -f "${PREFIX}/bin/LichtFeld-Studio"
        rm -rf "${PREFIX}/extensions"
        rm -rf "${PREFIX}/share/LichtFeld-Studio"
        rm -rf "${PREFIX}/share/doc/LichtFeld-Studio"
        rm -rf "${PREFIX}/include/RmlUi"
        rm -rf "${PREFIX}/include/lunasvg"
        rm -f "${PREFIX}/lib/liblfs_"*.so*
        rm -f "${PREFIX}/lib/libRmlUi"*.so*
        rm -f "${PREFIX}/lib/liblunasvg"*.so*
        rm -f "${PREFIX}/lib/libplutovg"*.so*
        rm -f "${PREFIX}/lib/libRmlUi"*.a
        rm -f "${PREFIX}/lib/liblunasvg"*.a
        rm -f "${PREFIX}/lib/libplutovg"*.a
        rm -rf "${PREFIX}/lib/cmake/RmlUi"
        rm -rf "${PREFIX}/lib/cmake/lunasvg"
        rm -rf "${PREFIX}/lib/cmake/plutovg"
        rm -f "${PREFIX}/lib/pkgconfig/lunasvg.pc"
        rm -f "${PREFIX}/lib/pkgconfig/plutovg.pc"
        rm -rf "${PREFIX}/lib/python"
        ;;
    vcpkg)
        ;;
esac
