// SPDX-License-Identifier: MIT
#include "ndiv_fg_dx12.h"
#include <cstdio>
#include <xess_fg/xefg_swapchain_d3d12.h>
#include <xell/xell_d3d12.h>

namespace {
namespace sdk {
xefg_swapchain_handle_t fg = nullptr;
xell_context_handle_t latency = nullptr;
ComPtr<ID3D12Resource> color[2];
uint32_t count = 0;
bool enabled = false;
bool low_latency = false;
uint32_t first_id = 0;
bool copied = false;

uint32_t create(const NdSwapDesc &args, IDXGISwapChain1 **out) {
	auto xr = xefgSwapChainD3D12CreateContext(gpu.device, &fg);
	if (xr < 0 || !fg) return fail(10, xr);
	xefgSwapChainSetLoggingCallback(fg, XEFG_SWAPCHAIN_LOGGING_LEVEL_WARNING, [](const char *message, xefg_swapchain_logging_level_t level, void *) {
		std::fprintf(stderr, "NDIV XeSS-FG %d | %s\n", int(level), message);
	}, nullptr);
	const auto ll = xellD3D12CreateContext(gpu.device, &latency);
	if (ll || !latency) return fail(11, ll);
	xr = xefgSwapChainSetLatencyReduction(fg, latency);
	if (xr < 0) return fail(12, xr);
	xefg_swapchain_properties_t props{};
	xr = xefgSwapChainGetProperties(fg, &props);
	if (xr < 0 || !props.maxSupportedInterpolations) return fail(13, xr);
	xefg_swapchain_d3d12_init_params_t init{};
	init.initFlags = XEFG_SWAPCHAIN_INIT_FLAG_INVERTED_DEPTH;
	init.uiMode = XEFG_SWAPCHAIN_UI_MODE_HUDLESS_UITEXTURE;
	init.maxInterpolatedFrames = (std::min)(3u, props.maxSupportedInterpolations);
	DXGI_SWAP_CHAIN_FULLSCREEN_DESC fs{};
	fs.Windowed = TRUE;
	xr = xefgSwapChainD3D12InitFromSwapChainDesc(fg, static_cast<HWND>(args.hwnd),
			static_cast<const DXGI_SWAP_CHAIN_DESC1 *>(args.desc), &fs, gpu.queue, static_cast<IDXGIFactory2 *>(args.factory), &init);
	if (xr < 0) return fail(14, xr);
	xr = xefgSwapChainD3D12GetSwapChainPtr(fg, IID_PPV_ARGS(out));
	if (xr < 0 || !*out) return fail(15, xr);
	count = init.maxInterpolatedFrames;
	state.max_multiplier = count + 1;
	return 0;
}

bool set_latency(bool on) {
	if (low_latency == on) return true;
	if (!gpu.idle()) {
		fail(22, gpu.device->GetDeviceRemovedReason());
		return false;
	}
	xell_sleep_params_t params{};
	params.bLowLatencyMode = on;
	const auto rc = xellSetSleepMode(latency, &params);
	if (rc != XELL_RESULT_SUCCESS) {
		fail(23, rc);
		return false;
	}
	// Already queued frames never called xellSleep for this epoch. XeLL
	// rejects markers (including PresentStart) without that first call.
	first_id = frame_counter + 1;
	low_latency = on;
	state.latency_reporting = on;
	return true;
}

void timing_failed(uint32_t stage, xell_result_t rc) {
	// Publish only the first failed call and its SDK result as a pair.
	uint64_t expected = 0;
	timing_error.compare_exchange_strong(expected, (uint64_t(stage) << 32) | uint32_t(rc));
}

void start(uint32_t id) {
	if (!low_latency || timing_error.load()) return;
	const auto rc = xellSleep(latency, id);
	if (rc != XELL_RESULT_SUCCESS) {
		timing_failed(20, rc);
		return;
	}
	++sleeps;
	sdk::marker(id, 0);
}

void marker(uint32_t id, uint32_t index) {
	if (!low_latency || int32_t(id - first_id) < 0 || timing_error.load()) return;
	const auto rc = xellAddMarkerData(latency, id, static_cast<xell_latency_marker_type_t>(index));
	if (rc != XELL_RESULT_SUCCESS) timing_failed(40 + index, rc);
	else ++markers;
}

void off() {
	if (enabled) {
		const auto rc = xefgSwapChainSetEnabled(fg, 0);
		if (rc < 0) fail(24, rc);
		enabled = false;
	}
}

void suspend() {
	if (latency) set_latency(false);
	for (auto &layer : color) layer.Reset();
	copied = false;
}

void destroy() {
	off();
	suspend();
	if (fg) xefgSwapChainDestroy(fg);
	if (latency) xellDestroyContext(latency);
	latency = nullptr;
	fg = nullptr;
	count = 0;
	low_latency = false;
}

bool warm(const NdPresentation &f) {
	// The simulation of this frame may have begun with XeLL off. The
	// game's layer validation interval precedes the first interpolated ID.
	if (!low_latency) {
		std::unique_lock<std::shared_mutex> lock(lifetime);
		if (!set_latency(true)) return false;
	}
	// Godot creates mutable (typeless) viewport textures. Intel requires
	// the exact same typed SDR format as the swap chain for BOTH UI inputs.
	if (color[0] && color[1]) return true;
	D3D12_HEAP_PROPERTIES heap{};
	heap.Type = D3D12_HEAP_TYPE_DEFAULT;
	heap.CreationNodeMask = heap.VisibleNodeMask = 1;
	D3D12_RESOURCE_DESC desc{};
	desc.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
	desc.Width = f.camera.output_width;
	desc.Height = f.camera.output_height;
	desc.DepthOrArraySize = desc.MipLevels = 1;
	desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
	desc.SampleDesc.Count = 1;
	for (auto &layer : color) {
		const auto rc = gpu.device->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc,
				D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&layer));
		if (FAILED(rc)) {
			fail(25, rc);
			return false;
		}
	}
	return true;
}

void cold() {
	if (low_latency) {
		std::unique_lock<std::shared_mutex> lock(lifetime);
		set_latency(false);
	}
}

bool prepare(uint32_t id, const NdPresentation &f, uint32_t multiplier) {
	if (int32_t(id - first_id) < 0) return false;
	const auto &c = f.camera;
	if (count != multiplier - 1) {
		const auto rc = xefgSwapChainSetNumInterpolatedFrames(fg, multiplier - 1);
		if (rc < 0) {
			fail(26, rc);
			return false;
		}
		count = multiplier - 1;
	}
	xefg_swapchain_frame_constant_data_t constants{};
	std::memcpy(constants.viewMatrix, f.view, sizeof(f.view));
	std::memcpy(constants.projectionMatrix, c.projection, sizeof(c.projection));
	constants.jitterOffsetX = c.jitter_x;
	constants.jitterOffsetY = c.jitter_y;
	constants.motionVectorScaleX = float(c.width);
	constants.motionVectorScaleY = float(c.height);
	constants.resetHistory = c.reset || !enabled || state.configured_multiplier != multiplier;
	constants.frameRenderTime = f.delta_ms;
	xefg_swapchain_result_t xr{};
	if (!enabled) {
		xr = xefgSwapChainSetEnabled(fg, 1);
		if (xr < 0) {
			fail(33, xr);
			return false;
		}
		enabled = true;
	}
	xr = xefgSwapChainTagFrameConstants(fg, id, &constants);
	if (xr < 0) {
		fail(27, xr);
		return false;
	}
	const xefg_swapchain_resource_type_t types[] = {XEFG_SWAPCHAIN_RES_DEPTH, XEFG_SWAPCHAIN_RES_MOTION_VECTOR,
			XEFG_SWAPCHAIN_RES_HUDLESS_COLOR, XEFG_SWAPCHAIN_RES_UI};
	for (int i = 0; i < 4; ++i) {
		xefg_swapchain_d3d12_resource_data_t tag{};
		tag.type = types[i];
		tag.validity = XEFG_SWAPCHAIN_RV_UNTIL_NEXT_PRESENT;
		tag.resourceSize = {i < 2 ? c.width : c.output_width, i < 2 ? c.height : c.output_height};
		tag.pResource = i < 2 ? static_cast<ID3D12Resource *>(f.textures[i]) : color[i-2].Get();
		tag.incomingState = D3D12_RESOURCE_STATE_COPY_SOURCE;
		xr = xefgSwapChainD3D12TagFrameResource(fg, nullptr, id, &tag);
		if (xr < 0) {
			fail(28 + i, xr);
			return false;
		}
	}
	xr = xefgSwapChainSetPresentId(fg, id);
	if (xr < 0) {
		fail(32, xr);
		return false;
	}
	auto *cmd = gpu.begin(f);
	if (!cmd) {
		fail(34, gpu.device->GetDeviceRemovedReason());
		return false;
	}
	for (int i = 0; i < 2; ++i) {
		auto *layer = color[i].Get();
		if (copied) transition(cmd, layer, D3D12_RESOURCE_STATE_COPY_SOURCE, D3D12_RESOURCE_STATE_COPY_DEST);
		copy_color(cmd, layer, f.textures[2+i]);
		transition(cmd, layer, D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_COPY_SOURCE);
	}
	if (!gpu.submit()) {
		fail(35, gpu.device->GetDeviceRemovedReason());
		return false;
	}
	copied = true;
	return true;
}

void presented(uint32_t) {
	xefg_swapchain_present_status_t info{};
	const auto rc = xefgSwapChainGetLastPresentStatus(fg, &info);
	state.fg_status = uint32_t(rc ? rc : info.frameGenResult);
	if (rc < 0 || info.frameGenResult < 0) {
		fail(36, state.fg_status);
		return;
	}
	if (!rc && info.isFrameGenEnabled && info.framesPresented <= state.max_multiplier) report(info.framesPresented);
}
} // namespace sdk
} // namespace
