"""Stage local release binaries for Godot's Windows exporter. No network access."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory

LIBRARY = "godot_latency_upscaling.windows.template_release.x86_64.dll"
NVIDIA = (
    "nvngx_dlss.dll", "nvngx_dlssg.dll", "sl.common.dll", "sl.dlss.dll",
    "sl.dlss_g.dll", "sl.interposer.dll", "sl.pcl.dll", "sl.reflex.dll",
    "3rd-party-licenses.md", "license.txt", "nvngx_dlss.license.txt",
)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def prepare(plugin, ffx, nvidia=None, ngx=None, present=None, fsr_fg=None, xess=None, xess_fg=None):
    root = Path(__file__).resolve().parent
    target = root / "local"
    if target.exists():
        raise FileExistsError(f"Move the previous staging directory out of the project first: {target}")
    addon = plugin / "addons/latency_upscaling"
    files = {
        LIBRARY: addon / "bin" / LIBRARY,
        "SR-LICENSE": plugin / "LICENSE",
        "SR-THIRD_PARTY_NOTICES.md": plugin / "THIRD_PARTY_NOTICES.md",
        "amd/license.md": ffx / "docs/license.md",
    }
    def vendor_file(rel, source, expected):
        # Git checkouts may normalize a text notice on Windows. Ship the
        # original file but check its contents independently of line endings.
        value = hashlib.sha256(source.read_bytes().replace(b"\r\n", b"\n")).hexdigest() if source.suffix == ".txt" else digest(source)
        if value != expected:
            raise ValueError(f"Unexpected vendor file {source.name}. Check the SDK release and binary checkout.")
        files[rel] = source

    for stem, expected in {
        "loader_dx12": "e2191d3c0828be45eb8affd4e3ec0378f2293adc345b772a7170edcf3b021ecb",
        "loader_vk": "38a56a01fb3565c0757d9f5c1e4e69de4b65e5f2e5769b323b200dc1f142bab9",
        "upscaler_dx12": "aad4fccccb29084a655f9a4f9f613bd22c8c03fb4a0f8840148cc6543b4ccace",
        "upscaler_vk": "4a7e895af6e0b615d40a84d59eb8c2b1054ad91cdd0c739567940270d51bdab7",
    }.items():
        name = f"amd_fidelityfx_{stem}.dll"
        vendor_file("amd/" + name, ffx / "signedbin" / name, expected)

    if fsr_fg:
        name = "amd_fidelityfx_framegeneration_vk.dll"
        vendor_file("amd/" + name, ffx / "signedbin" / name,
                    "d002dabff8c5e71eaa715fc99438cd4dc81230262a7897b16bc402efec3498b4")
        name = "amd_fidelityfx_framegeneration_dx12.dll"
        vendor_file("amd/" + name, ffx / "signedbin" / name,
                    "e6843252f58b0341a0d80f6a20bc0d840643ee95bc48c22cac08745344577bb6")
        files["amd/ndiv_fsr.dll"] = fsr_fg
    if bool(xess) != bool(xess_fg):
        raise ValueError("Supply --xess and --xess-fg together")
    if xess:
        vendor_file("intel/libxell.dll", xess / "bin/libxell.dll",
                    "d2030dcd694fda8f2ec7e044b13e6db8f0b56d4ba9113a5efad334e3f3ded8c7")
        vendor_file("intel/libxess_fg.dll", xess / "bin/libxess_fg.dll",
                    "ec5e0c65e075570c6ede72618bb666d0be0c2e10b2ea9762c0fe8cb8e375ab27")
        vendor_file("intel/LICENSE.txt", xess / "LICENSE.txt",
                    "e15ca2a10f34d836cfff59922c35dd9277ae8068353abb588c851f9d16d4737d")
        files["intel/ndiv_xess.dll"] = xess_fg

    if nvidia:
        lock = json.loads((addon / "nvidia_runtime.lock.json").read_text(encoding="utf-8"))
        if lock["tag"] != "v2.14.1":
            raise ValueError("Expected the Streamline v2.14.1 release lock")
        for name in NVIDIA:
            path = nvidia / name
            if digest(path) != lock["files"][name]["sha256"]:
                raise ValueError(f"Runtime file does not match the release lock: {name}")
            files[f"nvidia/{name}"] = path
        files["nvidia/ndiv_ngx.dll"] = ngx
        if present:
            files["nvidia/ndiv_present.dll"] = present

    # Godot copies shared libraries beside the executable. Dependency values
    # are destination directories there. Paths below are descriptor-relative.
    deps = {}
    with TemporaryDirectory(dir=root, prefix=".stage-") as tmp:
        stage = Path(tmp) / "local"
        for rel, source in files.items():
            dest = stage / "bin" / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)
            if rel != LIBRARY:
                deps[f"bin/{rel}"] = rel.partition("/")[0] if "/" in rel else ""
        (stage / "bin/.gdignore").touch()
        (stage / "latency_upscaling.gdextension").write_text(
            '[configuration]' "\n"
            'entry_symbol = "godot_latency_upscaling_init"' "\n"
            'compatibility_minimum = "4.7"' "\n"
            'reloadable = false' "\n\n"
            '[libraries]' "\n"
            f'windows.x86_64 = "bin/{LIBRARY}"' "\n\n"
            '[dependencies]' "\n"
            'windows.release.x86_64 = ' + json.dumps(deps, indent=2) + "\n",
            encoding="utf-8", newline="\n",
        )
        stage.rename(target)
    print(f"Staged {len(files)} files under {target}. Reimport the project before exporting.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plugin", type=Path, required=True, help="Patched godot-latency-upscaling checkout")
    parser.add_argument("--ffx", type=Path, required=True, help="AMD SDK Kits/FidelityFX")
    parser.add_argument("--nvidia", type=Path, help="Local verified Streamline release files")
    parser.add_argument("--ngx", type=Path, help="The built ndiv_ngx.dll")
    parser.add_argument("--present", type=Path, help="Optional ndiv_present.dll for D3D12 Reflex and frame generation")
    parser.add_argument("--fsr-fg", type=Path, help="Stage ndiv_fsr.dll and the DX12 and Vulkan FSR 3.1 frame generation runtimes")
    parser.add_argument("--xess", type=Path, help="Intel XeSS SDK v3.0.2 root (FG and XeLL only)")
    parser.add_argument("--xess-fg", type=Path, help="Optional ndiv_xess.dll for DX12 and bridged Vulkan XeSS frame generation")
    args = parser.parse_args()
    if args.present and not args.nvidia:
        parser.error("--present requires the production NVIDIA runtime")
    if bool(args.nvidia) != bool(args.ngx):
        parser.error("supply --nvidia and --ngx together, or omit both to stage without NVIDIA")
    prepare(**vars(args))
