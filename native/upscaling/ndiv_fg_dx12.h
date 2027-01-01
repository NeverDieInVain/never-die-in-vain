// SPDX-License-Identifier: MIT
#pragma once

// Internal to the two DX12 FG adapters. Each DLL owns one primary SDR chain.
// The renderer has already submitted both layers and the temporal resolve to
// the same direct queue. The game thread can be one simulation ahead.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_6.h>
#include <wrl/client.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstring>
#include <mutex>
#include <shared_mutex>
#include <string>
#include "world_present_abi.h"

namespace {
using Microsoft::WRL::ComPtr;

struct Gpu {
	ID3D12Device *device = nullptr;
	ID3D12CommandQueue *queue = nullptr;
	IDXGISwapChain3 *chain = nullptr; // borrowed from Godot until suspend(true)
	ComPtr<ID3D12Fence> fence;
	struct Slot {
		ComPtr<ID3D12CommandAllocator> allocator;
		ComPtr<ID3D12GraphicsCommandList> list;
		ComPtr<ID3D12Resource> keep[4];
		UINT64 retire = 0;
	} slots[3];
	uint32_t head = 0;
	UINT64 serial = 0;

	bool idle() {
		if (!fence) return true;
		const UINT64 value = ++serial;
		return SUCCEEDED(queue->Signal(fence.Get(), value)) && SUCCEEDED(fence->SetEventOnCompletion(value, nullptr));
	}

	void drain() {
		idle();
		for (auto &slot : slots) slot = {};
		head = 0;
	}

	ID3D12GraphicsCommandList *begin(const NdPresentation &f) {
		auto &slot = slots[head];
		if (slot.retire > fence->GetCompletedValue() && FAILED(fence->SetEventOnCompletion(slot.retire, nullptr))) return nullptr;
		if (!slot.allocator) {
			if (FAILED(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&slot.allocator))) ||
					FAILED(device->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, slot.allocator.Get(), nullptr, IID_PPV_ARGS(&slot.list)))) return nullptr;
		} else if (FAILED(slot.allocator->Reset()) || FAILED(slot.list->Reset(slot.allocator.Get(), nullptr))) {
			return nullptr;
		}
		for (int i = 0; i < 4; ++i) slot.keep[i] = static_cast<ID3D12Resource *>(f.textures[i]);
		return slot.list.Get();
	}

	bool submit() {
		auto &slot = slots[head];
		if (FAILED(slot.list->Close())) return false;
		ID3D12CommandList *work[] = {slot.list.Get()};
		queue->ExecuteCommandLists(1, work);
		return true;
	}

	bool retire() {
		auto &slot = slots[head];
		slot.retire = ++serial;
		head = (head + 1) % 3;
		return SUCCEEDED(queue->Signal(fence.Get(), slot.retire));
	}

	bool matches(const NdPresentation &f) const {
		const auto &c = f.camera;
		DXGI_SWAP_CHAIN_DESC1 sc{};
		if (!chain || !c.width || !c.height || c.width > c.output_width || c.height > c.output_height ||
				!(c.near_z > 0 && c.far_z > c.near_z && c.fov_y > 0 && c.fov_y < 3.142f) ||
				FAILED(chain->GetDesc1(&sc)) || sc.Width != c.output_width || sc.Height != c.output_height ||
				sc.Format != DXGI_FORMAT_R8G8B8A8_UNORM) return false;
		for (int i = 0; i < 4; ++i) {
			auto *tex = static_cast<ID3D12Resource *>(f.textures[i]);
			if (!tex) return false;
			for (int j = 0; j < i; ++j) if (tex == f.textures[j]) return false;
			const auto d = tex->GetDesc();
			if (d.Dimension != D3D12_RESOURCE_DIMENSION_TEXTURE2D || d.SampleDesc.Count != 1 || d.DepthOrArraySize != 1 ||
					d.Width != (i < 2 ? c.width : c.output_width) || d.Height != (i < 2 ? c.height : c.output_height)) return false;
			if (i >= 2 && d.Format != sc.Format && d.Format != DXGI_FORMAT_R8G8B8A8_TYPELESS) return false;
		}
		return true;
	}
} gpu;

void transition(ID3D12GraphicsCommandList *cmd, ID3D12Resource *r, D3D12_RESOURCE_STATES from, D3D12_RESOURCE_STATES to) {
	D3D12_RESOURCE_BARRIER b{};
	b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
	b.Transition = { r, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, from, to };
	cmd->ResourceBarrier(1, &b);
}

void copy_color(ID3D12GraphicsCommandList *cmd, ID3D12Resource *dst, void *src) {
	D3D12_TEXTURE_COPY_LOCATION to{}, from{};
	to.pResource = dst;
	from.pResource = static_cast<ID3D12Resource *>(src);
	to.Type = from.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
	cmd->CopyTextureRegion(&to, 0, 0, 0, &from, nullptr);
}

std::shared_mutex lifetime;
std::mutex status_lock;
NdPresentState state{}, snapshot{};
std::atomic<uint64_t> sleeps{}, markers{};
// The simulation and presentation threads can both report timing errors.
std::atomic<uint64_t> timing_error{};
uint32_t frame_counter = 0;
bool live = false;
bool pending = false;

void publish() {
	std::lock_guard<std::mutex> lock(status_lock);
	snapshot = state;
}

void query(NdPresentState *out) {
	std::lock_guard<std::mutex> lock(status_lock);
	*out = snapshot;
	out->sleeps = sleeps.load();
	out->markers = markers.load();
}

uint32_t fail(uint32_t stage, uint32_t result) {
	state.reason = stage;
	state.last_error = result;
	state.available = 0;
	++state.errors;
	return stage;
}

void clear_report() {
	state.active = state.last_presented = state.configured_multiplier = 0;
	state.report_count = state.reported_frames = state.report_time_us = 0;
}

void report(uint32_t actual) {
	state.last_presented = actual;
	state.active = state.layer_valid && actual > 1;
	if (state.active) ++state.generated_presents;
	state.reported_frames += actual;
	++state.report_count;
	state.report_time_us = uint64_t(std::chrono::duration_cast<std::chrono::microseconds>(
			std::chrono::steady_clock::now().time_since_epoch()).count());
}

// Implemented once in each vendor DLL. No competing DXGI proxy or second
// vendor's imports are loaded into the process by the chosen adapter.
namespace sdk {
uint32_t create(const NdSwapDesc &args, IDXGISwapChain1 **out);
void suspend();
void destroy();
void start(uint32_t id);
void marker(uint32_t id, uint32_t index);
void off();
void cold();
bool warm(const NdPresentation &frame);
bool prepare(uint32_t id, const NdPresentation &frame, uint32_t multiplier);
void presented(uint32_t id);
} // namespace sdk

void close_runtime() {
	std::unique_lock<std::shared_mutex> lock(lifetime);
	if (!live) return;
	live = false;
	gpu.drain();
	sdk::destroy();
	gpu = {};
	state = {};
	pending = false;
	timing_error = 0;
	publish();
}

bool bind_chain(void *sc, void *window) {
	if (!live || !sc || !window) return false;
	gpu.chain = static_cast<IDXGISwapChain3 *>(sc);
	state.supported = state.provisioned = state.proxy = state.available = 1;
	publish();
	return true;
}

void suspend(bool release) {
	std::unique_lock<std::shared_mutex> lock(lifetime);
	if (!live) return;
	sdk::off();
	gpu.drain();
	sdk::suspend();
	if (release) gpu.chain = nullptr;
	pending = false;
	clear_report();
	state.layer_valid = 0;
	publish();
}

void *start() {
	std::shared_lock<std::shared_mutex> lock(lifetime);
	if (!live) return nullptr;
	if (++frame_counter == 0) ++frame_counter;
	sdk::start(frame_counter);
	return reinterpret_cast<void *>(uintptr_t(frame_counter));
}

void marker(void *token, uint32_t index) {
	std::shared_lock<std::shared_mutex> lock(lifetime);
	if (live && token && index <= 5) sdk::marker(uint32_t(uintptr_t(token)), index);
}

void before(void *token, const NdPresentation *f, uint32_t multiplier, uint32_t interval) {
	pending = false;
	state.active = state.layer_valid = state.last_presented = 0;
	const uint64_t timing = timing_error.load();
	if (timing && state.available) fail(uint32_t(timing >> 32), uint32_t(timing));
	if (state.available && token && f && !interval) {
		if (gpu.matches(*f)) {
			++state.pairs;
			state.layer_valid = 1;
			if (sdk::warm(*f) && multiplier >= 2 && multiplier <= state.max_multiplier) {
				pending = sdk::prepare(uint32_t(uintptr_t(token)), *f, multiplier);
			}
		} else {
			++state.invalid;
		}
	}
	if (pending) {
		state.configured_multiplier = multiplier;
		++state.tags;
	} else {
		sdk::off();
		if (!state.layer_valid || !state.available) sdk::cold();
		clear_report();
	}
}

void after(void *token, int32_t result) {
	if (token) marker(token, 5);
	++state.presents;
	if (pending) {
		if (result == S_OK) sdk::presented(uint32_t(uintptr_t(token)));
		else clear_report();
		if (!gpu.retire()) fail(21, uint32_t(gpu.device->GetDeviceRemovedReason()));
	}
	publish();
}
} // namespace

extern "C" __declspec(dllexport) uint32_t ndiv_fg_create_v1(NdPresentAPI *api, uint32_t size, const NdSwapDesc *args, void **out) {
	if (!api || size != sizeof(*api) || !args || !args->device || !args->queue || !args->factory || !args->hwnd ||
			!args->desc || !args->folder || !out || live) return 2;
	std::unique_lock<std::shared_mutex> lock(lifetime);
	*out = nullptr;
	gpu.device = static_cast<ID3D12Device *>(args->device);
	gpu.queue = static_cast<ID3D12CommandQueue *>(args->queue);
	state = {};
	uint32_t rc = 0;
	auto hr = gpu.device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&gpu.fence));
	ComPtr<IDXGISwapChain1> sc;
	if (FAILED(hr)) rc = fail(3, hr);
	else rc = sdk::create(*args, sc.GetAddressOf());
	if (rc || !sc) {
		const DWORD code = state.last_error;
		sc.Reset();
		sdk::destroy();
		gpu = {};
		SetLastError(code);
		return rc ? rc : 4;
	}
	*api = {close_runtime, nullptr, bind_chain, suspend, [](uint32_t) {}, start, marker, before, after, query};
	*out = sc.Detach();
	live = true;
	return 0;
}
