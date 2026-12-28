// NDIV-VR.exe: starts the NDIV.exe beside it in VR, for players (PlayVR.bat is the same from the project folder).
// The game's pack is found by the exe's own name, so a renamed copy of NDIV.exe can't do this.
// Anything passed to it goes on to the game, after its own switches (the last one wins: --xr-mode off for a test).
// VULKAN: what PlayVR.bat runs on; builds default to DIRECTX 12, which nobody has tried in a headset.
// AMD CARDS: their Vulkan driver crashed every mission load on the RX 9070 (DIRECTX 12 is the game's default for that), so a
// player on one is told first and can stop. Not asked when a renderer or --headless is given, or with VR off.
// Build: tools/build_vr_launcher.sh. tools/export_release.sh puts it in the build.
#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#include <windows.h>
#include <initguid.h>
#include <dxgi1_6.h>
#include <shlwapi.h>
#include <stdio.h>
#include <wchar.h>

#define ARGS L"--xr-mode on --rendering-driver vulkan --fullscreen"

static wchar_t game[32768], dir[32768], cmd[32768];

static int fail(const wchar_t *text) {
	MessageBoxW(NULL, text, L"Never Die in Vain VR", MB_OK | MB_ICONERROR);
	return 1;
}

// The card the game will pick (the fastest) is an AMD one.
static int on_amd(void) {
	IDXGIFactory6 *f = NULL;
	IDXGIAdapter1 *a = NULL;
	DXGI_ADAPTER_DESC1 d;
	int amd = 0;
	if (FAILED(CreateDXGIFactory1(&IID_IDXGIFactory6, (void **)&f))) return 0;
	if (SUCCEEDED(IDXGIFactory6_EnumAdapterByGpuPreference(f, 0, DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE, &IID_IDXGIAdapter1, (void **)&a))) {
		if (SUCCEEDED(IDXGIAdapter1_GetDesc1(a, &d))) amd = d.VendorId == 0x1002;
		IDXGIAdapter1_Release(a);
	}
	IDXGIFactory6_Release(f);
	return amd;
}

static int asks_nothing(const wchar_t *args) {
	return wcsstr(args, L"--headless") || wcsstr(args, L"--rendering-driver") || wcsstr(args, L"--xr-mode off");
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE prev, PWSTR args, int show) {
	(void)inst; (void)prev; (void)show;
	DWORD n = GetModuleFileNameW(NULL, dir, 32000);
	if (n == 0 || n >= 32000) return fail(L"Couldn't find the game's folder.");
	wchar_t *cut = wcsrchr(dir, L'\\');
	if (!cut) return fail(L"Couldn't find the game's folder.");
	*cut = 0;
	swprintf_s(game, 32768, L"%ls\\NDIV.exe", dir);
	if (!PathFileExistsW(game))
		return fail(L"NDIV.exe isn't here. Unzip the whole folder and keep NDIV-VR.exe next to NDIV.exe.");
	if (_snwprintf_s(cmd, 32768, _TRUNCATE, L"\"%ls\" " ARGS L" %ls", game, args ? args : L"") < 0)
		return fail(L"Too many launch options.");
	if (!asks_nothing(args ? args : L"") && on_amd()
			&& MessageBoxW(NULL, L"You have an AMD graphics card. VR runs on Vulkan, and on some AMD cards the game crashes on Vulkan when a mission loads.\n\nStart in VR anyway?",
				L"Never Die in Vain VR", MB_YESNO | MB_ICONWARNING) != IDYES)
		return 0;
	STARTUPINFOW si;
	PROCESS_INFORMATION pi;
	ZeroMemory(&si, sizeof(si));
	si.cb = sizeof(si);
	si.dwFlags = STARTF_USESTDHANDLES;  // (the export's check reads the game's output through it)
	si.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
	si.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
	si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
	if (!CreateProcessW(game, cmd, NULL, NULL, TRUE, 0, NULL, dir, &si, &pi))
		return fail(L"Windows couldn't start NDIV.exe.");
	AllowSetForegroundWindow(pi.dwProcessId);
	CloseHandle(pi.hThread);
	CloseHandle(pi.hProcess);
	return 0;
}
