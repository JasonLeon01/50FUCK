// One outstanding submission per game. Only the game thread touches Lua.
extern "C" {
#include <lauxlib.h>
#include <lua.h>
}

#include <string>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#else
#include <chrono>
#include <future>
#include <memory>
#ifdef _WIN32
#include <windows.h>
#include <winhttp.h>
#elif defined(__APPLE__)
#include <curl/curl.h>
#endif
#endif

namespace {
constexpr int MaxResponse = 16384;
constexpr int TimeoutMs = 10000;

#ifdef __EMSCRIPTEN__
// Use a simple form POST: the endpoint's CORS policy only allows Content-Type.
// clang-format off
EM_JS_DEPS(scoreUploadDeps, "$UTF8ToString");
EM_JS(int, startPost, (const char* form, int timeout), {
    if (Module['scoreUpload'] === null) return 0;
    Module['scoreUpload'] = null;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeout);
    fetch('https://h5mota.com/games/upload.php', {
        method: 'POST',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: UTF8ToString(form),
        redirect: 'error',
        signal: controller.signal
    }).then(response => response.ok ? response.arrayBuffer() : undefined)
      .then(body => { Module['scoreUpload'] = body; })
      .catch(() => { Module['scoreUpload'] = undefined; })
      .finally(() => clearTimeout(timer));
    return 1;
});

EM_JS(int, readPost, (char* buffer, int capacity), {
    const body = Module['scoreUpload'];
    if (body === null) return -1;
    delete Module['scoreUpload'];
    if (!body || body.byteLength > capacity) return 0;
    HEAPU8.set(new Uint8Array(body), buffer);
    return body.byteLength;
});
// clang-format on
#else
#if defined(_WIN32)
std::string post(std::string form) {
    using Handle = std::unique_ptr<void, decltype(&WinHttpCloseHandle)>;
    Handle session(WinHttpOpen(L"50FUCK", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                               nullptr, nullptr, 0),
                   WinHttpCloseHandle);
    if (!session ||
        !WinHttpSetTimeouts(session.get(), 3000, 3000, 3000, TimeoutMs)) {
        return {};
    }
    Handle host(WinHttpConnect(session.get(), L"h5mota.com",
                               INTERNET_DEFAULT_HTTPS_PORT, 0),
                WinHttpCloseHandle);
    if (!host) {
        return {};
    }
    Handle request(
        WinHttpOpenRequest(host.get(), L"POST", L"/games/upload.php", nullptr,
                           nullptr, nullptr, WINHTTP_FLAG_SECURE),
        WinHttpCloseHandle);
    DWORD policy = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
    const auto size = static_cast<DWORD>(form.size());
    if (!request ||
        !WinHttpSetOption(request.get(), WINHTTP_OPTION_REDIRECT_POLICY,
                          &policy, sizeof(policy)) ||
        !WinHttpSendRequest(
            request.get(),
            L"Content-Type: application/x-www-form-urlencoded\r\n",
            static_cast<DWORD>(-1), form.data(), size, size, 0) ||
        !WinHttpReceiveResponse(request.get(), nullptr)) {
        return {};
    }

    DWORD status = 0;
    DWORD length = sizeof(status);
    if (!WinHttpQueryHeaders(
            request.get(),
            WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr,
            &status, &length, nullptr) ||
        status < 200 || status >= 300) {
        return {};
    }
    std::string response;
    char chunk[1024];
    DWORD count = 0;
    while (WinHttpReadData(request.get(), chunk, sizeof(chunk), &count)) {
        if (count == 0) {
            return response;
        }
        if (response.size() + count > MaxResponse) {
            break;
        }
        response.append(chunk, count);
    }
    return {};
}
#elif defined(__APPLE__)
size_t appendResponse(char* data, size_t size, size_t count, void* context) {
    auto& response = *static_cast<std::string*>(context);
    const auto bytes = size * count;
    if (response.size() + bytes > MaxResponse) {
        return 0;
    }
    response.append(data, bytes);
    return bytes;
}

std::string post(const std::string& form) {
    std::unique_ptr<CURL, decltype(&curl_easy_cleanup)> request(
        curl_easy_init(), curl_easy_cleanup);
    if (!request) {
        return {};
    }
    std::string response;
    curl_easy_setopt(request.get(), CURLOPT_URL,
                     "https://h5mota.com/games/upload.php");
    curl_easy_setopt(request.get(), CURLOPT_POSTFIELDS, form.c_str());
    curl_easy_setopt(request.get(), CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(request.get(), CURLOPT_TIMEOUT_MS,
                     static_cast<long>(TimeoutMs));
    curl_easy_setopt(request.get(), CURLOPT_WRITEFUNCTION, appendResponse);
    curl_easy_setopt(request.get(), CURLOPT_WRITEDATA, &response);
    if (curl_easy_perform(request.get()) != CURLE_OK) {
        return {};
    }
    long status = 0;
    curl_easy_getinfo(request.get(), CURLINFO_RESPONSE_CODE, &status);
    return status >= 200 && status < 300 ? response : std::string{};
}
#else
std::string post(const std::string&) {
    return {};
}
#endif

std::future<std::string> pending;

bool inFlight() {
    return pending.valid() && pending.wait_for(std::chrono::seconds(0)) !=
                                  std::future_status::ready;
}
#endif

int start(lua_State* state) {
    const char* form = luaL_checkstring(state, 1);
#ifdef __EMSCRIPTEN__
    lua_pushboolean(state, startPost(form, TimeoutMs));
#else
    bool started = false;
    if (!inFlight()) {
        try {
            pending = std::async(std::launch::async, post, std::string(form));
            started = true;
        } catch (const std::exception&) {
            // Thread creation can fail. Never retry an uncertain POST.
        }
    }
    lua_pushboolean(state, started);
#endif
    return 1;
}

// No result while pending, empty string for transport failure, JSON otherwise.
int poll(lua_State* state) {
#ifdef __EMSCRIPTEN__
    char buffer[MaxResponse];
    const int length = readPost(buffer, sizeof(buffer));
    if (length < 0) {
        return 0;
    }
    lua_pushlstring(state, buffer, length);
#else
    if (inFlight()) {
        return 0;
    }
    std::string response;
    if (pending.valid()) {
        try {
            response = pending.get();
        } catch (const std::exception&) {
            response.clear();
        }
    }
    lua_pushlstring(state, response.data(), response.size());
#endif
    return 1;
}
}  // namespace

extern "C" int luaopen_ScoreUpload(lua_State* state) {
    static const luaL_Reg functions[] = {
        {"start", start}, {"poll", poll}, {nullptr, nullptr}};
    luaL_newlib(state, functions);
    return 1;
}
