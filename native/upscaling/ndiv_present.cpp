// SPDX-License-Identifier: MIT
// Optional Windows adapter. The Godot engine loads this DLL only for its
// primary NVIDIA D3D12 swapchain. Use the Streamline SDK v2.14.1 headers.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_6.h>
#include <wrl/client.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>
#include <vector>
#include <sl.h>
#include <sl_dlss_g.h>
#include <sl_pcl.h>
#include <sl_reflex.h>
#include <chrono>
#include <sl_security.h>

#include "world_present_abi.h"

namespace {
using Microsoft::WRL::ComPtr;
using Token = sl::FrameToken;
constexpr auto OK = sl::Result::eOk;
const sl::ViewportHandle viewport(0);
constexpr auto until_present = sl::ResourceLifecycle::eValidUntilPresent;
constexpr sl::BufferType types[] = { sl::kBufferTypeDepth, sl::kBufferTypeMotionVectors,
	sl::kBufferTypeHUDLessColor, sl::kBufferTypeUIColorAndAlpha };

struct Runtime {
	HMODULE lib = nullptr;
	bool started = false;
	uint32_t multiplier = 0;
	bool tagged = false;
	bool faulted = false;
	std::wstring dir;
	const wchar_t *path = nullptr;
	ComPtr<IDXGIFactory4> proxy;
	IDXGISwapChain3 *chain = nullptr; // borrowed only between bind and release
	HWND window = nullptr;
	PFun_slInit *init = nullptr;
	PFun_slShutdown *shutdown = nullptr;
	PFun_slUpgradeInterface *upgrade = nullptr;
	PFun_slGetNativeInterface *get_native = nullptr;
	PFun_slSetD3DDevice *set_device = nullptr;
	PFun_slIsFeatureSupported *supported = nullptr;
	PFun_slSetFeatureLoaded *set_loaded = nullptr;
	PFun_slGetFeatureFunction *feature = nullptr;
	PFun_slGetNewFrameToken *new_token = nullptr;
	PFun_slSetConstants *constants = nullptr;
	PFun_slSetTagForFrame *set_tags = nullptr;
	PFun_slReflexGetState *reflex_get = nullptr;
	PFun_slReflexSetOptions *reflex_set = nullptr;
	PFun_slReflexSleep *sleep = nullptr;
	PFun_slPCLSetMarker *mark = nullptr;
	PFun_slDLSSGGetState *fg_get = nullptr;
	PFun_slDLSSGSetOptions *fg_set = nullptr;
};
Runtime sdk;
std::mutex monitor;
NdPresentState state{};
std::atomic<uint32_t> requested{ 0 }, async_error{ 0 };
std::atomic<uint64_t> marker_count{ 0 }, sleep_count{ 0 };
uint32_t last_mode = UINT32_MAX; // game thread
unsigned bad_status = 0;

void query(NdPresentState *out) {
	std::lock_guard<std::mutex> lock(monitor);
	*out = state;
	out->markers = marker_count.load();
	out->sleeps = sleep_count.load();
}

void failed(uint32_t code, uint32_t stage) {
	state.last_error = code;
	state.reason = stage;
	++state.errors;
}

void on_error(const sl::APIError &error) {
	// Called on the presentation worker, including inside Present.
	async_error.store(static_cast<uint32_t>(error.hres));
}

void configure(uint32_t mode) {
	requested.store(std::min(mode, 2u));
}

void mark(void *ptr, uint32_t kind) {
	if (!ptr || (kind > 5 && kind != 8)) {
		return;
	}
	const auto rc = sdk.mark(static_cast<sl::PCLMarker>(kind), *static_cast<Token *>(ptr));
	if (rc == OK) {
		++marker_count;
	} else {
		std::lock_guard<std::mutex> lock(monitor);
		failed(uint32_t(rc), 12);
	}
}

void *start() {
	// Call exactly once before collecting Windows events. Sleep and PCL
	// markers accompany every token, including when Reflex is set to Off.
	uint32_t mode = requested.load();
	if (mode != last_mode) {
		sl::ReflexOptions opt{};
		opt.mode = static_cast<sl::ReflexMode>(mode);
		auto rc = sdk.reflex_set(opt);
		std::lock_guard<std::mutex> lock(monitor);
		if (rc != OK) {
			failed(uint32_t(rc), 10);
			state.reflex_supported = 0;
			state.available = 0;
			return nullptr;
		}
		state.applied_mode = last_mode = mode;
	}
	Token *token = nullptr;
	auto rc = sdk.new_token(token, nullptr);
	if (rc == OK && token) {
		rc = sdk.sleep(*token);
		if (rc == OK) {
			++sleep_count;
			mark(token, 0);
			return token;
		}
	}
	std::lock_guard<std::mutex> lock(monitor);
	failed(uint32_t(rc), 11);
	state.available = 0;
	return nullptr;
}

sl::float4x4 matrix(const float *p) {
	sl::float4x4 m;
	for (uint32_t row = 0; row < 4; ++row, p += 4) {
		m.setRow(row, sl::float4(p[0], p[1], p[2], p[3]));
	}
	return m;
}

sl::float3 vec(const float *p) {
	return sl::float3(p[0], p[1], p[2]);
}

sl::Constants frame_constants(const NdCamera &in) {
	sl::Constants c{};
	c.cameraViewToClip = matrix(in.projection);
	c.clipToCameraView = matrix(in.inverse);
	c.clipToPrevClip = matrix(in.reprojection);
	c.prevClipToClip = matrix(in.inverse_reprojection);
	static const float identity[] = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };
	c.clipToLensClip = matrix(identity);
	c.jitterOffset = sl::float2(in.jitter_x, in.jitter_y);
	c.mvecScale = sl::float2(1.0f, 1.0f); // Godot writes current-to-previous UV motion.
	c.cameraPinholeOffset = sl::float2(0.0f, 0.0f);
	c.cameraPos = vec(in.eye);
	c.cameraUp = vec(in.up);
	c.cameraRight = vec(in.right);
	c.cameraFwd = vec(in.forward);
	c.cameraNear = in.near_z;
	c.cameraFar = in.far_z;
	c.cameraFOV = in.fov_y;
	c.cameraAspectRatio = float(in.output_width) / float(in.output_height);
	c.depthInverted = sl::Boolean::eTrue;
	c.cameraMotionIncluded = sl::Boolean::eTrue;
	c.motionVectors3D = sl::Boolean::eFalse;
	c.reset = in.reset ? sl::Boolean::eTrue : sl::Boolean::eFalse;
	c.orthographicProjection = sl::Boolean::eFalse;
	c.motionVectorsDilated = sl::Boolean::eFalse;
	c.motionVectorsJittered = sl::Boolean::eFalse;
	return c;
}

bool matches(const NdPresentation &frame) {
	const auto &c = frame.camera;
	if (!sdk.chain || !c.width || !c.height || c.width > c.output_width || c.height > c.output_height ||
			!(c.near_z > 0 && c.far_z > c.near_z && c.fov_y > 0 && c.fov_y < 3.142f)) {
		return false;
	}
	DXGI_SWAP_CHAIN_DESC1 sc{};
	if (FAILED(sdk.chain->GetDesc1(&sc)) || sc.Width != c.output_width || sc.Height != c.output_height ||
			(sc.Format != DXGI_FORMAT_R8G8B8A8_UNORM && sc.Format != DXGI_FORMAT_B8G8R8A8_UNORM)) {
		return false; // The game's two UI shaders output SDR.
	}
	for (int i = 0; i < 4; ++i) {
		auto *tex = static_cast<ID3D12Resource *>(frame.textures[i]);
		if (!tex) {
			return false;
		}
		for (int j = 0; j < i; ++j) {
			if (frame.textures[j] == tex) {
				return false;
			}
		}
		const auto desc = tex->GetDesc();
		if (desc.Dimension != D3D12_RESOURCE_DIMENSION_TEXTURE2D || desc.SampleDesc.Count != 1 ||
				desc.DepthOrArraySize != 1 || desc.Width != (i < 2 ? c.width : c.output_width) ||
				desc.Height != (i < 2 ? c.height : c.output_height)) {
			return false;
		}
	}
	return true;
}

sl::Result set_frame(const Token &token, const NdPresentation &frame) {
	auto constants = frame_constants(frame.camera);
	auto rc = sdk.constants(constants, token, viewport);
	if (rc != OK) {
		return rc;
	}
	// Godot schedules a final read of these textures with COPY_FROM. No more
	// passes write to them before Present. The default blocking queue mode
	// orders next-frame writers after Streamline's input processing.
	sl::Resource resources[4]{};
	sl::ResourceTag tags[4]{};
	for (int i = 0; i < 4; ++i) {
		auto *tex = static_cast<ID3D12Resource *>(frame.textures[i]);
		const auto desc = tex->GetDesc();
		resources[i] = sl::Resource(sl::ResourceType::eTex2d, tex, nullptr, nullptr, D3D12_RESOURCE_STATE_COPY_SOURCE);
		resources[i].nativeFormat = static_cast<uint32_t>(desc.Format);
		resources[i].width = static_cast<uint32_t>(desc.Width);
		resources[i].height = desc.Height;
		resources[i].mipLevels = desc.MipLevels;
		resources[i].arrayLayers = 1;
		tags[i] = sl::ResourceTag(&resources[i], types[i], until_present);
	}
	return sdk.set_tags(token, viewport, tags, 4, nullptr);
}

void clear_tags(const Token *token) {
	if (!sdk.tagged || !token) {
		return;
	}
	sl::ResourceTag tags[4]{};
	for (int i = 0; i < 4; ++i) {
		tags[i] = sl::ResourceTag(nullptr, types[i], until_present);
	}
	const auto rc = sdk.set_tags(*token, viewport, tags, 4, nullptr);
	if (rc != OK) {
		failed(uint32_t(rc), 15);
	}
	sdk.tagged = false;
}

bool change_fg(uint32_t multiplier) {
	// 2x, 3x and 4x include one rendered frame. A stale preference must
	// never issue a higher request than the current swapchain supports.
	if (multiplier < 2 || multiplier > 4 || multiplier > state.max_multiplier) {
		multiplier = 0;
	}
	if (multiplier == sdk.multiplier) {
		return true;
	}
	if (!sdk.fg_set) {
		return false;
	}
	sl::DLSSGOptions opts{};
	opts.mode = multiplier ? sl::DLSSGMode::eOn : sl::DLSSGMode::eOff;
	opts.numFramesToGenerate = multiplier ? multiplier - 1 : 1;
	opts.enableUserInterfaceRecomposition = sl::Boolean::eTrue;
	opts.queueParallelismMode = sl::DLSSGQueueParallelismMode::eBlockPresentingClientQueue;
	opts.onErrorCallback = on_error;
	const auto rc = sdk.fg_set(viewport, opts);
	if (rc != OK) {
		failed(uint32_t(rc), 16);
		sdk.faulted = true;
		state.available = 0;
		state.active = 0;
		return false;
	}
	sdk.multiplier = multiplier;
	state.configured_multiplier = multiplier;
	state.report_count = state.reported_frames = state.report_time_us = 0;
	state.last_presented = 0;
	state.active = 0;
	if (multiplier) {
		state.fg_status = 0;
	}
	bad_status = 0;
	return true;
}

void suspend(bool release_chain) {
	std::lock_guard<std::mutex> lock(monitor);
	change_fg(0);
	state.last_presented = 0;
	state.active = state.layer_valid = 0;
	if (release_chain) {
		sdk.window = nullptr;
		sdk.chain = nullptr;
		state.proxy = state.available = 0;
	}
}

void before_present(void *ptr, const NdPresentation *frame, uint32_t multiplier, uint32_t interval) {
	std::lock_guard<std::mutex> lock(monitor);
	auto *token = static_cast<Token *>(ptr);
	state.layer_valid = 0;
	state.last_presented = 0;
	if (auto err = async_error.exchange(0)) {
		failed(err, 17);
		sdk.faulted = true;
		state.available = 0;
	}
	if (!token || !frame || !matches(*frame) || sdk.faulted) {
		if (frame) {
			++state.invalid;
		}
		change_fg(0);
		clear_tags(token);
		return;
	}
	// Tag the full, freshly validated tuple while warming up. Never switch
	// interpolation on merely because the game requested it.
	const auto rc = set_frame(*token, *frame);
	if (rc != OK) {
		failed(uint32_t(rc), 14);
		++state.invalid;
		change_fg(0);
		clear_tags(token);
		return;
	}
	sdk.tagged = true;
	++state.pairs;
	++state.tags;
	state.layer_valid = 1;
	const bool focused = sdk.window && GetForegroundWindow() == sdk.window && !IsIconic(sdk.window);
	const auto &camera = frame->camera;
	const bool large_enough = std::min(camera.output_width, camera.output_height) >= state.min_dimension;
	change_fg(state.available && state.applied_mode && focused && !interval && large_enough ? multiplier : 0);
}

void after_present(void *ptr, int32_t result) {
	auto *token = static_cast<Token *>(ptr);
	mark(token, 5);
	std::lock_guard<std::mutex> lock(monitor);
	if (result != S_OK || !token) {
		if (FAILED(result)) {
			failed(static_cast<uint32_t>(result), 18);
			sdk.faulted = true;
			state.available = 0;
		}
		change_fg(0);
		state.active = state.layer_valid = 0;
		return;
	}
	++state.presents;
	if (sdk.multiplier && sdk.fg_get) {
		// This counter is reset by each query. Query once per real Present
		// here. Sampling it at the game's UI rate would count ordinary frames.
		sl::DLSSGState now{};
		const auto rc = sdk.fg_get(viewport, now, nullptr);
		state.fg_status = uint32_t(now.status);
		if (rc != OK || state.fg_status != 0) {
			state.report_count = state.reported_frames = state.report_time_us = 0;
			state.active = 0;
			if (rc != OK || ++bad_status > 8) {
				failed(rc != OK ? uint32_t(rc) : state.fg_status, 19);
				state.available = 0;
				sdk.faulted = true;
				change_fg(0);
			}
			return;
		}
		bad_status = 0;
		state.max_multiplier = now.numFramesToGenerateMax + 1;
		state.last_presented = now.numFramesActuallyPresented;
		// Sum actual SDK reports (including dropped interpolation). No
		// extrapolation from a requested multiplier or the engine frame rate.
		++state.report_count;
		state.reported_frames += state.last_presented;
		state.report_time_us = uint64_t(std::chrono::duration_cast<std::chrono::microseconds>(
				std::chrono::steady_clock::now().time_since_epoch()).count());
		state.active = state.layer_valid && state.last_presented >= 2;
		if (state.active) {
			++state.generated_presents;
		}
	} else if (state.available && state.layer_valid && sdk.fg_get) {
		// Drain pre-activation history, including startup and menus.
		sl::DLSSGState discarded{};
		sdk.fg_get(viewport, discarded, nullptr);
	}
}

void *factory() {
	return sdk.proxy.Get();
}

bool bind_chain(void *sc, void *window) {
	if (!sc || !window || sdk.chain) {
		return false;
	}
	std::lock_guard<std::mutex> lock(monitor);
	ComPtr<IDXGISwapChain3> native;
	const auto rc = sdk.get_native(sc, reinterpret_cast<void **>(native.GetAddressOf()));
	if (rc != OK || !native || native.Get() == sc) {
		failed(uint32_t(rc), 8);
		return false;
	}
	sdk.chain = static_cast<IDXGISwapChain3 *>(sc);
	sdk.window = static_cast<HWND>(window);
	state.proxy = 1;
	if (state.provisioned && !sdk.faulted && sdk.fg_get) {
		sl::DLSSGState info{};
		const auto result = sdk.fg_get(viewport, info, nullptr);
		state.available = 0;
		if (result == OK) {
			state.min_dimension = info.minWidthOrHeight;
			state.max_multiplier = info.numFramesToGenerateMax + 1;
			state.available = state.max_multiplier >= 2 && state.reflex_supported;
		} else {
			failed(uint32_t(result), 9);
		}
	}
	return true;
}

void close_runtime() {
	suspend(true);
	sdk.proxy.Reset();
	if (sdk.started) {
		sdk.shutdown();
	}
	if (sdk.lib) {
		FreeLibrary(sdk.lib);
	}
	sdk = Runtime{};
	state = {};
	requested.store(0);
	async_error.store(0);
	marker_count.store(0);
	sleep_count.store(0);
	last_mode = UINT32_MAX;
	bad_status = 0;
}

template <typename T>
bool load(T *&proc, const char *name) {
	proc = reinterpret_cast<T *>(GetProcAddress(sdk.lib, name));
	return proc != nullptr;
}

template <typename T>
bool feature(sl::Feature id, T *&proc, const char *name) {
	void *fn = nullptr;
	if (sdk.feature(id, name, fn) != OK || !fn) {
		return false;
	}
	proc = reinterpret_cast<T *>(fn);
	return true;
}

// The device is created by Godot. Only the factory used for the primary HWND
// is upgraded through the SDK. Manual mode leaves the rest of the engine native.
uint32_t open_runtime(const wchar_t *dir, ID3D12Device *device, bool want_fg) {
	sdk.dir = dir;
	sdk.path = sdk.dir.c_str();
	const std::wstring file = sdk.dir + L"\\sl.interposer.dll";
	if (!sl::security::verifyEmbeddedSignature(file.c_str())) {
		return 2;
	}
	sdk.lib = LoadLibraryExW(file.c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
	if (!sdk.lib || !load(sdk.init, "slInit") || !load(sdk.shutdown, "slShutdown") ||
			!load(sdk.set_device, "slSetD3DDevice") || !load(sdk.upgrade, "slUpgradeInterface") ||
			!load(sdk.get_native, "slGetNativeInterface") || !load(sdk.supported, "slIsFeatureSupported") ||
			!load(sdk.set_loaded, "slSetFeatureLoaded") || !load(sdk.feature, "slGetFeatureFunction") ||
			!load(sdk.new_token, "slGetNewFrameToken") || !load(sdk.constants, "slSetConstants") ||
			!load(sdk.set_tags, "slSetTagForFrame")) {
		return 3;
	}
	static const sl::Feature features[] = { sl::kFeatureReflex, sl::kFeaturePCL, sl::kFeatureDLSS_G };
	sl::Preferences prefs{};
	prefs.pathsToPlugins = &sdk.path;
	prefs.numPathsToPlugins = 1;
	prefs.flags = sl::PreferenceFlags::eUseManualHooking | sl::PreferenceFlags::eUseDXGIFactoryProxy |
			sl::PreferenceFlags::eDisableCLStateTracking | sl::PreferenceFlags::eUseFrameBasedResourceTagging;
	prefs.featuresToLoad = features;
	prefs.numFeaturesToLoad = 3;
	prefs.renderAPI = sl::RenderAPI::eD3D12;
	prefs.engine = sl::EngineType::eCustom;
	prefs.engineVersion = "Godot 4.7";
	prefs.projectId = NDIV_NGX_PROJECT_ID;
	prefs.logLevel = sl::LogLevel::eOff;
	if (sdk.init(prefs, sl::kSDKVersion) != OK) {
		return 4;
	}
	sdk.started = true;
	if (sdk.set_device(device) != OK) {
		return 5;
	}
	LUID luid = device->GetAdapterLuid();
	sl::AdapterInfo gpu{};
	gpu.deviceLUID = reinterpret_cast<uint8_t *>(&luid);
	gpu.deviceLUIDSizeInBytes = sizeof(luid);
	const auto support = sdk.supported(sl::kFeatureDLSS_G, gpu);
	state.support_result = static_cast<uint32_t>(support);
	state.supported = support == OK;
	switch (support) {
		case sl::Result::eErrorOSDisabledHWS: strcpy_s(state.support_hint, "ENABLE HAGS"); break;
		case sl::Result::eErrorDriverOutOfDate: strcpy_s(state.support_hint, "UPDATE DRIVER"); break;
		case sl::Result::eErrorOSOutOfDate: strcpy_s(state.support_hint, "UPDATE WINDOWS"); break;
		case sl::Result::eErrorNoSupportedAdapterFound:
		case sl::Result::eErrorAdapterNotSupported: strcpy_s(state.support_hint, "GPU UNSUPPORTED"); break;
		default: break; // Avoid guessing a reason from a generic plugin failure.
	}
	// Unload the FG plugin before normal swapchain creation if the player
	// left it off. No asynchronous FG presentation queue on that path.
	if (state.supported && !want_fg && sdk.set_loaded(sl::kFeatureDLSS_G, false) != OK) {
		return 6;
	}
	if (sdk.supported(sl::kFeatureReflex, gpu) != OK ||
			!feature(sl::kFeatureReflex, sdk.reflex_get, "slReflexGetState") ||
			!feature(sl::kFeatureReflex, sdk.reflex_set, "slReflexSetOptions") ||
			!feature(sl::kFeatureReflex, sdk.sleep, "slReflexSleep") ||
			!feature(sl::kFeaturePCL, sdk.mark, "slPCLSetMarker")) {
		return 7;
	}
	sl::ReflexState info{};
	if (sdk.reflex_get(info) != OK || !info.lowLatencyAvailable) {
		return 7;
	}
	state.reflex_supported = 1;
	state.latency_reporting = info.latencyReportAvailable;
	state.ping_message = info.statsWindowMessage;
	state.max_multiplier = 1; // bind_chain obtains the SDK ceiling
	if (state.supported && want_fg &&
			feature(sl::kFeatureDLSS_G, sdk.fg_set, "slDLSSGSetOptions") &&
			feature(sl::kFeatureDLSS_G, sdk.fg_get, "slDLSSGGetState")) {
		sl::DLSSGOptions opts{};
		opts.mode = sl::DLSSGMode::eOff;
		opts.onErrorCallback = on_error;
		const auto configured = sdk.fg_set(viewport, opts);
		state.provisioned = configured == OK;
		if (!state.provisioned) {
			failed(uint32_t(configured), 20);
		}
	}
	if (FAILED(CreateDXGIFactory2(0, IID_PPV_ARGS(&sdk.proxy))) ||
			sdk.upgrade(reinterpret_cast<void **>(sdk.proxy.GetAddressOf())) != OK) {
		return 8;
	}
	return 0;
}
} // namespace

extern "C" __declspec(dllexport) uint32_t ndiv_present_open_v2(
		NdPresentAPI *api, uint32_t bytes, const wchar_t *dir, void *device, bool fg) {
	if (!api || bytes != sizeof(NdPresentAPI) || !dir || !device || sdk.lib) {
		return 1;
	}
	const uint32_t error = open_runtime(dir, static_cast<ID3D12Device *>(device), fg);
	if (error) {
		close_runtime();
		return error;
	}
	*api = { close_runtime, factory, bind_chain, suspend, configure, start, mark, before_present, after_present, query };
	return 0;
}
