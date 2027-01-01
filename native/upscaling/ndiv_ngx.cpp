// SPDX-License-Identifier: MIT
// Optional NGX integration. Build with the maintainer's own project GUID and SDK.
#ifndef NDIV_NGX_PROJECT_ID
#error Define NDIV_NGX_PROJECT_ID as a quoted project GUID
#endif
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <d3d12.h>
#include <nvsdk_ngx_helpers.h>
#include <string>
#include "world_ngx_abi.h"

namespace {
ID3D12Device *device = nullptr;
NVSDK_NGX_Parameter *params = nullptr;
NVSDK_NGX_Handle *handle = nullptr;
NVSDK_NGX_FeatureCommonInfo info{};
std::wstring search_path;
const wchar_t *folder = nullptr;
uint32_t optimal_width = 0, optimal_height = 0;
constexpr NVSDK_NGX_PerfQuality_Value modes[] = {
	NVSDK_NGX_PerfQuality_Value_MaxQuality,
	NVSDK_NGX_PerfQuality_Value_DLAA,
	NVSDK_NGX_PerfQuality_Value_MaxQuality,
	NVSDK_NGX_PerfQuality_Value_Balanced,
	NVSDK_NGX_PerfQuality_Value_MaxPerf,
	NVSDK_NGX_PerfQuality_Value_UltraPerformance,
	NVSDK_NGX_PerfQuality_Value_MaxQuality // NDIV Ultra Quality at 75% within the Quality range
};
constexpr NVSDK_NGX_DLSS_Hint_Render_Preset presets[] = {
	NVSDK_NGX_DLSS_Hint_Render_Preset_Default, NVSDK_NGX_DLSS_Hint_Render_Preset_J,
	NVSDK_NGX_DLSS_Hint_Render_Preset_K, NVSDK_NGX_DLSS_Hint_Render_Preset_L,
	NVSDK_NGX_DLSS_Hint_Render_Preset_M
};
constexpr const char *preset_keys[] = {
	NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_DLAA, NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Quality,
	NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Balanced, NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_Performance,
	NVSDK_NGX_Parameter_DLSS_Hint_Render_Preset_UltraPerformance
};
}

extern "C" __declspec(dllexport) uint32_t ndiv_ngx_open(void *native, const wchar_t *runtime, const wchar_t *data) {
	if (!native || !runtime || !data || device) return 0xF0000001u;
	auto *current = static_cast<ID3D12Device *>(native);
	search_path = runtime;
	folder = search_path.c_str();
	info.PathListInfo.Path = &folder;
	info.PathListInfo.Length = 1;
	auto code = NVSDK_NGX_D3D12_Init_with_ProjectID(NDIV_NGX_PROJECT_ID,
			NVSDK_NGX_ENGINE_TYPE_CUSTOM, "Godot-4.7.2", data, current, &info);
	if (NVSDK_NGX_FAILED(code)) return uint32_t(code);
	device = current;
	code = NVSDK_NGX_D3D12_GetCapabilityParameters(&params);
	if (NVSDK_NGX_FAILED(code)) return uint32_t(code);
	int available = 0;
	code = NVSDK_NGX_Parameter_GetI(params, NVSDK_NGX_Parameter_SuperSampling_Available, &available);
	if (NVSDK_NGX_FAILED(code)) return uint32_t(code);
	return available ? 0 : 0xF0000002u;
}

extern "C" __declspec(dllexport) uint32_t ndiv_ngx_record_v2(WorldNgxFrame *p) {
	if (!p || !p->command_list || !device || !params) return 0xF0000003u;
	auto *cmd = static_cast<ID3D12GraphicsCommandList *>(p->command_list);
	if (!handle) {
		if (p->quality < 1 || p->quality > 6 || p->preset > 4) return 0xF0000004u;
		const auto quality = modes[p->quality];
		unsigned int max_w = 0, max_h = 0, min_w = 0, min_h = 0;
		float sharpness = 0;
		auto code = NGX_DLSS_GET_OPTIMAL_SETTINGS(params, p->out_w, p->out_h, quality,
				&optimal_width, &optimal_height, &max_w, &max_h, &min_w, &min_h, &sharpness);
		if (NVSDK_NGX_FAILED(code)) return uint32_t(code);
		// NGX UltraQuality may report 0x0. The local 75% mode uses Quality
		// only when NGX confirms this exact input is in range.
		if (p->quality == 6 && (!max_w || !max_h || p->w < min_w || p->h < min_h ||
				p->w > max_w || p->h > max_h)) return 0xF0000005u;
		// Clear stale hints too when returning from a manual preset to Auto.
		for (auto name : preset_keys) {
			NVSDK_NGX_Parameter_SetUI(params, name, static_cast<unsigned int>(presets[p->preset]));
		}
		NVSDK_NGX_DLSS_Create_Params create{};
		create.Feature = { p->w, p->h, p->out_w, p->out_h, quality };
		create.InFeatureCreateFlags = NVSDK_NGX_DLSS_Feature_Flags_IsHDR | NVSDK_NGX_DLSS_Feature_Flags_MVLowRes |
				NVSDK_NGX_DLSS_Feature_Flags_DepthInverted | NVSDK_NGX_DLSS_Feature_Flags_AutoExposure;
		code = NGX_D3D12_CREATE_DLSS_EXT(cmd, 1, 1, &handle, params, &create);
		if (NVSDK_NGX_FAILED(code)) return uint32_t(code);
		p->reset = 1;
	}
	p->recommended_w = optimal_width;
	p->recommended_h = optimal_height;
	NVSDK_NGX_D3D12_DLSS_Eval_Params d{};
	d.Feature.pInColor = static_cast<ID3D12Resource *>(p->color);
	d.Feature.pInOutput = static_cast<ID3D12Resource *>(p->output);
	d.pInDepth = static_cast<ID3D12Resource *>(p->depth);
	d.pInMotionVectors = static_cast<ID3D12Resource *>(p->motion);
	d.InJitterOffsetX = p->jitter_x;
	d.InJitterOffsetY = p->jitter_y;
	d.InRenderSubrectDimensions.Width = p->w;
	d.InRenderSubrectDimensions.Height = p->h;
	d.InReset = int(p->reset);
	d.InMVScaleX = float(p->w);
	d.InMVScaleY = float(p->h);
	d.InPreExposure = 1.0f;
	d.InExposureScale = 1.0f;
	d.InFrameTimeDeltaInMsec = p->dt_ms;
	const auto code = NGX_D3D12_EVALUATE_DLSS_EXT(cmd, handle, params, &d);
	return NVSDK_NGX_SUCCEED(code) ? 0 : uint32_t(code);
}

extern "C" __declspec(dllexport) uint32_t ndiv_ngx_release() {
	if (!handle) return 0;
	auto code = NVSDK_NGX_D3D12_ReleaseFeature(handle);
	handle = nullptr;
	return NVSDK_NGX_SUCCEED(code) ? 0 : uint32_t(code);
}

extern "C" __declspec(dllexport) void ndiv_ngx_close() {
	ndiv_ngx_release();
	if (params) NVSDK_NGX_D3D12_DestroyParameters(params);
	if (device) NVSDK_NGX_D3D12_Shutdown1(device);
	params = nullptr;
	device = nullptr;
}
