"""Build the optional NGX and Streamline adapters from an x64 VS developer environment."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import uuid


def project_id_for_name(name):
    """Match the default in godot-latency-upscaling's src/dlss/project_id.cpp."""
    digest = hashlib.sha256(("godot-latency-upscaling:" + name).encode("utf-8")).digest()
    data = bytearray(digest[:16])
    data[6] = (data[6] & 0x0F) | 0x80
    data[8] = (data[8] & 0x3F) | 0x80
    return str(uuid.UUID(bytes=bytes(data)))


def build(engine, sdk, project_id, out, streamline=None):
    src = Path(__file__).resolve().with_name("ndiv_ngx.cpp")
    sdk = sdk.resolve()
    inc = sdk / "include" if (sdk / "include/nvsdk_ngx.h").is_file() else sdk
    lib = sdk / "lib/Windows_x86_64/nvsdk_ngx_d.lib"
    if not lib.is_file():
        lib = sdk / "nvsdk_ngx_d.lib"
    if not lib.is_file() or not (inc / "nvsdk_ngx_helpers.h").is_file():
        raise ValueError("NGX SDK headers and x64 release MD library required")
    abi = engine.resolve() / "drivers/d3d12"
    if not (abi / "world_ngx_abi.h").is_file():
        raise ValueError("Apply the NDIV world upscaling engine patch first")
    args = [
        "cl.exe", "/nologo", "/std:c++17", "/W4", "/O2", "/EHsc", "/MD", "/LD",
        f'/DNDIV_NGX_PROJECT_ID="{uuid.UUID(project_id)}"',
        "/I" + str(abi), "/I" + str(inc), str(src), str(lib),
        "d3d12.lib", "dxgi.lib", "advapi32.lib", "user32.lib", "shell32.lib", "version.lib",
        "/link", "/OUT:ndiv_ngx.dll",
    ]
    out.mkdir(exist_ok=True, parents=True)
    subprocess.run(args, cwd=out, check=True)
    if streamline:
        headers = streamline.resolve() / "include"
        if not (headers / "sl_dlss_g.h").is_file() or not (abi / "world_present_abi.h").is_file():
            raise ValueError("Streamline 2.14.1 headers and presentation ABI required")
        subprocess.run([
            "cl.exe", "/nologo", "/std:c++17", "/EHsc", "/W4", "/O2", "/MD", "/LD",
            "/DUNICODE", "/D_UNICODE", f'/DNDIV_NGX_PROJECT_ID="{uuid.UUID(project_id)}"',
            "/I" + str(abi), "/I" + str(headers), str(src.with_name("ndiv_present.cpp")),
            "d3d12.lib", "dxgi.lib", "user32.lib", "wintrust.lib", "crypt32.lib",
            "/link", "/OUT:ndiv_present.dll",
        ], cwd=out, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk", type=Path, required=True)
    parser.add_argument("--engine", type=Path, required=True)
    project = parser.add_mutually_exclusive_group(required=True)
    project.add_argument("--project-id", help="Explicit GUID matching latency_upscaling/dlss/project_id")
    project.add_argument("--project-name", help="Exact application/config/name for the Vulkan default ID")
    parser.add_argument("--streamline", type=Path, help="Streamline SDK root for optional D3D12 Reflex and frame generation")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent / "build-ngx")
    args = parser.parse_args()
    if args.project_name is not None:
        if not args.project_name.strip():
            parser.error("--project-name cannot be empty")
        args.project_id = project_id_for_name(args.project_name)
    build(args.engine, args.sdk, args.project_id, args.out, args.streamline)
