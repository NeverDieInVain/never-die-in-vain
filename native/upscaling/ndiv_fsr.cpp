// SPDX-License-Identifier: MIT
#include "ndiv_fg_dx12.h"

#define PLATFORM_WINDOWS
#pragma warning(push)
#pragma warning(disable:4459)
#include <api/include/ffx_api_loader.h>
#include <framegeneration/include/ffx_framegeneration.h>
#include <framegeneration/include/dx12/ffx_api_framegeneration_dx12.h>
#pragma warning(pop)

namespace {
namespace sdk {
HMODULE module = nullptr;
ffxFunctions fx{};
ffxContext swap = nullptr, fg = nullptr;
ffxOverrideVersion selected{};
ComPtr<ID3D12Resource> ui;
uint64_t frame_id = 0;
bool enabled = false;
bool copied = false;
std::atomic<uint64_t> dispatched{};
std::atomic<uint32_t> dispatch_error{};
UINT last_count = 0;
bool valid_count = false;

uint32_t create(const NdSwapDesc &args, IDXGISwapChain1 **out) {
	const std::wstring base = std::wstring(args.folder) + L"\\amd_fidelityfx_";
	if (GetFileAttributesW((base + L"framegeneration_dx12.dll").c_str()) == INVALID_FILE_ATTRIBUTES) return fail(10, GetLastError());
	module = LoadLibraryExW((base + L"loader_dx12.dll").c_str(), nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
	if (!module) return fail(11, GetLastError());
	ffxLoadFunctions(&fx, module);
	if (!fx.Query || !fx.CreateContext || !fx.Configure || !fx.Dispatch || !fx.DestroyContext) return fail(12, ERROR_PROC_NOT_FOUND);
	D3D12_FEATURE_DATA_SHADER_MODEL sm{D3D_SHADER_MODEL_6_2};
	if (FAILED(gpu.device->CheckFeatureSupport(D3D12_FEATURE_SHADER_MODEL, &sm, sizeof(sm))) ||
			sm.HighestShaderModel < D3D_SHADER_MODEL_6_2) return fail(13, uint32_t(E_NOINTERFACE));
	// The signed v2.4 runtime also contains ML providers. Request FSR 3.1.6
	// explicitly, independent of which super resolution SDK ran this frame.
	ffxQueryDescGetVersions q{};
	q.header.type = FFX_API_QUERY_DESC_TYPE_GET_VERSIONS;
	q.createDescType = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION;
	q.device = gpu.device;
	uint64_t ids[32]{}, count = 32;
	const char *names[32]{};
	q.versionIds = ids;
	q.versionNames = names;
	q.outputCount = &count;
	uint32_t rc = fx.Query(nullptr, &q.header);
	if (rc || count > 32) return fail(14, rc);
	for (uint64_t i = 0; i < count; ++i) {
		if (names[i] && !std::strcmp(names[i], "3.1.6")) selected.versionId = ids[i];
	}
	if (!selected.versionId) return fail(15, FFX_API_RETURN_NO_PROVIDER);
	selected.header.type = FFX_API_DESC_TYPE_OVERRIDE_VERSION;
	ffxCreateContextDescFrameGenerationSwapChainVersionDX12 ver{};
	ver.header.type = FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATIONSWAPCHAIN_VERSION_DX12;
	ver.version = FFX_FRAMEGENERATION_SWAPCHAIN_DX12_VERSION;
	ffxCreateContextDescFrameGenerationSwapChainForHwndDX12 make{};
	make.header = { FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATIONSWAPCHAIN_FOR_HWND_DX12, &ver.header };
	ComPtr<IDXGISwapChain4> result;
	make.swapchain = result.GetAddressOf();
	make.hwnd = static_cast<HWND>(args.hwnd);
	DXGI_SWAP_CHAIN_DESC1 desc = *static_cast<DXGI_SWAP_CHAIN_DESC1 *>(args.desc);
	make.desc = &desc;
	DXGI_SWAP_CHAIN_FULLSCREEN_DESC fullscreen{};
	fullscreen.Windowed = TRUE;
	make.fullscreenDesc = &fullscreen;
	make.dxgiFactory = static_cast<IDXGIFactory2 *>(args.factory);
	make.gameQueue = gpu.queue;
	rc = fx.CreateContext(&swap, &make.header, nullptr);
	if (rc || !swap || !result) return fail(16, rc);
	auto hr = result->QueryInterface(IID_PPV_ARGS(out));
	if (FAILED(hr)) return fail(17, hr);
	state.max_multiplier = 2;
	return 0;
}

void wait_presents() {
	if (!swap) return;
	ffxDispatchDescFrameGenerationSwapChainWaitForPresentsDX12 wait{};
	wait.header.type = FFX_API_DISPATCH_DESC_TYPE_FRAMEGENERATIONSWAPCHAIN_WAIT_FOR_PRESENTS_DX12;
	auto rc = fx.Dispatch(&swap, &wait.header);
	if (rc) fail(18, rc);
}

ffxReturnCode_t interpolate(ffxDispatchDescFrameGeneration *job, void *) {
	const auto rc = fx.Dispatch(&fg, &job->header);
	if (rc != FFX_API_RETURN_OK) {
		job->numGeneratedFrames = 0;
		dispatch_error.store(rc);
	} else if (job->numGeneratedFrames) {
		dispatched.store(job->frameID);
	}
	return rc;
}

uint32_t register_ui(bool on) {
	ffxConfigureDescFrameGenerationSwapChainRegisterUiResourceDX12 cfg{};
	cfg.header.type = FFX_API_CONFIGURE_DESC_TYPE_FRAMEGENERATIONSWAPCHAIN_REGISTERUIRESOURCE_DX12;
	if (on) {
		cfg.uiResource = ffxApiGetResourceDX12(ui.Get(), FFX_API_RESOURCE_STATE_PIXEL_COMPUTE_READ);
		cfg.flags = FFX_FRAMEGENERATION_UI_COMPOSITION_FLAG_USE_PREMUL_ALPHA |
				FFX_FRAMEGENERATION_UI_COMPOSITION_FLAG_ENABLE_INTERNAL_UI_DOUBLE_BUFFERING;
	}
	return fx.Configure(&swap, &cfg.header);
}

uint32_t configure(bool on, uint32_t width = 0, uint32_t height = 0) {
	ffxConfigureDescFrameGeneration cfg{};
	cfg.header.type = FFX_API_CONFIGURE_DESC_TYPE_FRAMEGENERATION;
	cfg.swapChain = gpu.chain;
	cfg.frameGenerationEnabled = on;
	cfg.frameGenerationCallback = on ? interpolate : nullptr;
	cfg.frameID = frame_id;
	cfg.generationRect = {0, 0, int32_t(width), int32_t(height)};
	return fx.Configure(&fg, &cfg.header);
}

void off() {
	if (!enabled) return;
	wait_presents();
	auto rc = configure(false);
	if (rc) fail(24, rc);
	rc = register_ui(false);
	if (rc) fail(25, rc);
	enabled = valid_count = false;
}

void suspend() {
	wait_presents();
	if (fg) {
		fx.DestroyContext(&fg, nullptr);
		fg = nullptr;
	}
	ui.Reset();
	copied = false;
	dispatched = 0;
	dispatch_error = 0;
}

void destroy() {
	off();
	suspend();
	if (swap) fx.DestroyContext(&swap, nullptr);
	swap = nullptr;
	if (module) FreeLibrary(module);
	module = nullptr;
	fx = {};
	selected = {};
	frame_id = 0;
}

void start(uint32_t) {}
void marker(uint32_t, uint32_t) {}
void cold() {}

bool warm(const NdPresentation &f) {
	if (fg) return true;
	const auto &c = f.camera;
	ffxCreateBackendDX12Desc backend{};
	ffxCreateContextDescFrameGenerationVersion ver{};
	ffxCreateContextDescFrameGeneration make{};
	ver.header = {FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION_VERSION, &selected.header};
	ver.version = FFX_FRAMEGENERATION_VERSION;
	backend.header = {FFX_API_CREATE_CONTEXT_DESC_TYPE_BACKEND_DX12, &ver.header};
	backend.device = gpu.device;
	make.header = {FFX_API_CREATE_CONTEXT_DESC_TYPE_FRAMEGENERATION, &backend.header};
	make.flags = FFX_FRAMEGENERATION_ENABLE_DEPTH_INVERTED;
	make.displaySize = make.maxRenderSize = {c.output_width, c.output_height};
	make.backBufferFormat = ffxApiGetSurfaceFormatDX12(DXGI_FORMAT_R8G8B8A8_UNORM);
	auto rc = fx.CreateContext(&fg, &make.header, nullptr);
	if (rc || !fg) {
		fail(26, rc);
		return false;
	}
	ffxQueryGetProviderVersion actual{};
	actual.header.type = FFX_API_QUERY_DESC_TYPE_GET_PROVIDER_VERSION;
	rc = fx.Query(&fg, &actual.header);
	if (rc || actual.versionId != selected.versionId || !actual.versionName || std::strcmp(actual.versionName, "3.1.6")) {
		fail(27, rc);
		return false;
	}
	D3D12_HEAP_PROPERTIES heap{};
	heap.Type = D3D12_HEAP_TYPE_DEFAULT;
	heap.CreationNodeMask = heap.VisibleNodeMask = 1;
	D3D12_RESOURCE_DESC desc{};
	desc.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
	desc.Width = c.output_width;
	desc.Height = c.output_height;
	desc.DepthOrArraySize = desc.MipLevels = 1;
	desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
	desc.SampleDesc.Count = 1;
	auto hr = gpu.device->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc, D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&ui));
	if (FAILED(hr)) {
		fail(28, hr);
		return false;
	}
	return true;
}

bool prepare(uint32_t, const NdPresentation &f, uint32_t) {
	const auto &c = f.camera;
	const bool reset = c.reset || !enabled;
	++frame_id; // consecutive SDK IDs, independent of no-draw simulation ticks
	if (!enabled) {
		valid_count = SUCCEEDED(gpu.chain->GetLastPresentCount(&last_count));
		dispatched = 0;
	}
	ComPtr<ID3D12Resource> back;
	auto hr = gpu.chain->GetBuffer(gpu.chain->GetCurrentBackBufferIndex(), IID_PPV_ARGS(&back));
	if (FAILED(hr)) {
		fail(29, hr);
		return false;
	}
	auto rc = configure(true, c.output_width, c.output_height);
	if (rc) {
		fail(30, rc);
		return false;
	}
	enabled = true;
	rc = register_ui(true);
	if (rc) {
		fail(31, rc);
		return false;
	}
	auto *cmd = gpu.begin(f);
	if (!cmd) {
		fail(32, gpu.device->GetDeviceRemovedReason());
		return false;
	}
	ffxDispatchDescFrameGenerationPrepareV2 prep{};
	prep.header.type = FFX_API_DISPATCH_DESC_TYPE_FRAMEGENERATION_PREPARE_V2;
	prep.frameID = frame_id;
	prep.commandList = cmd;
	prep.renderSize = {c.width, c.height};
	prep.motionVectorScale = {float(c.width), float(c.height)};
	prep.jitterOffset = {c.jitter_x, c.jitter_y};
	prep.frameTimeDelta = f.delta_ms;
	prep.reset = reset;
	prep.cameraNear = c.near_z;
	prep.cameraFar = c.far_z;
	prep.cameraFovAngleVertical = c.fov_y;
	prep.viewSpaceToMetersFactor = 1.0f;
	prep.depth = ffxApiGetResourceDX12(static_cast<ID3D12Resource *>(f.textures[0]), FFX_API_RESOURCE_STATE_COPY_SRC);
	prep.motionVectors = ffxApiGetResourceDX12(static_cast<ID3D12Resource *>(f.textures[1]), FFX_API_RESOURCE_STATE_COPY_SRC);
	std::memcpy(prep.cameraPosition, c.eye, sizeof(c.eye));
	std::memcpy(prep.cameraUp, c.up, sizeof(c.up));
	std::memcpy(prep.cameraRight, c.right, sizeof(c.right));
	std::memcpy(prep.cameraForward, c.forward, sizeof(c.forward));
	rc = fx.Dispatch(&fg, &prep.header);
	if (rc) {
		cmd->Close();
		fail(33, rc);
		return false;
	}
	// Replace the *proxy* buffer only after successful Prepare. The SDK
	// interpolates scene colour and blends the UI onto real and generated
	// frames once. A disabled/unsupported path keeps Godot's full composite.
	const auto read = D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE | D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE;
	if (copied) transition(cmd, ui.Get(), read, D3D12_RESOURCE_STATE_COPY_DEST);
	copy_color(cmd, ui.Get(), f.textures[3]);
	transition(cmd, ui.Get(), D3D12_RESOURCE_STATE_COPY_DEST, read);
	transition(cmd, back.Get(), D3D12_RESOURCE_STATE_PRESENT, D3D12_RESOURCE_STATE_COPY_DEST);
	copy_color(cmd, back.Get(), f.textures[2]);
	transition(cmd, back.Get(), D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_PRESENT);
	if (!gpu.submit()) {
		fail(34, gpu.device->GetDeviceRemovedReason());
		return false;
	}
	copied = true;
	return true;
}

void presented(uint32_t) {
	if (dispatch_error.load()) {
		fail(35, dispatch_error.load());
		return;
	}
	// The presenter thread runs asynchronously. Count the underlying DXGI
	// submits, not calls into the proxy. Require successful dispatch too.
	UINT now = 0;
	if (FAILED(gpu.chain->GetLastPresentCount(&now))) {
		valid_count = false;
		return;
	}
	const UINT delta = now - last_count;
	last_count = now;
	if (valid_count && delta < 32 && dispatched.load()) {
		report(delta);
		// Multiple asynchronous jobs can finish in one sample. Accumulate
		// the full count for FPS, but report at most one pair per job.
		state.last_presented = (std::min)(delta, 2u);
	} else {
		state.report_count = state.reported_frames = state.report_time_us = 0;
	}
	valid_count = true;
}
} // namespace sdk
} // namespace
