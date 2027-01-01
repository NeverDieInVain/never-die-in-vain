"""Build optional, independent x64 DX12 frame generation adapters from a VS developer prompt."""
import argparse
from pathlib import Path
import subprocess


def build(engine, out, xess=None, ffx=None):
    src = Path(__file__).resolve().parent
    abi = engine.resolve() / "drivers/d3d12"
    if not (abi / "world_present_abi.h").is_file() or not (xess or ffx):
        raise ValueError("Provide the patched engine and --xess and/or --ffx")
    out.mkdir(exist_ok=True, parents=True)

    def compile_adapter(stem, includes, libs):
        subprocess.run([
            "cl.exe", "/nologo", "/std:c++17", "/W4", "/O2", "/EHsc", "/MD", "/LD",
            "/DUNICODE", "/D_UNICODE", "/I" + str(abi), "/I" + str(includes),
            str(src / (stem + ".cpp")), "d3d12.lib", "dxgi.lib", "user32.lib",
            *libs, "/link", "/OUT:" + stem + ".dll",
        ], cwd=out, check=True)

    if xess:
        kit = xess.resolve()
        compile_adapter("ndiv_xess", kit / "inc", [str(kit / "lib" / name) for name in ("libxell.lib", "libxess_fg.lib")])
    if ffx:
        compile_adapter("ndiv_fsr", ffx.resolve(), [])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--xess", type=Path, help="Intel XeSS SDK v3.0.2 root")
    parser.add_argument("--ffx", type=Path, help="FidelityFX SDK v2.4.0 Kits/FidelityFX directory")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent / "build-fg")
    build(**vars(parser.parse_args()))
