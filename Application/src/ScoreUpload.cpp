// Opening a game must never occupy the player's score submission slot.
// Only the game thread touches Lua.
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
#include <vector>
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
constexpr char FormType[] = "application/x-www-form-urlencoded";
constexpr char Boundary[] = "LudorkGameStartForm";

#ifdef __EMSCRIPTEN__
// Use a simple form POST: the endpoint's CORS policy only allows Content-Type.
// clang-format off
EM_JS_DEPS(scoreUploadDeps, "$UTF8ToString");
EM_JS(int, startPost, (const char* form, const char* contentType, int timeout, int score), {
    if (score && Module['scoreUpload'] === null) return 0;
    if (score) Module['scoreUpload'] = null;
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeout);
    fetch('https://h5mota.com/games/upload.php', {
        method: 'POST',
        headers: {'Content-Type': UTF8ToString(contentType)},
        body: UTF8ToString(form),
        credentials: 'same-origin',
        redirect: 'error',
        signal: controller.signal
    }).then(response => score && response.ok ? response.arrayBuffer() : undefined)
      .then(body => { if (score) Module['scoreUpload'] = body; })
      .catch(() => { if (score) Module['scoreUpload'] = undefined; })
      .finally(() => clearTimeout(timer));
    return 1;
});

// The portal also reads this localStorage key when the user next visits it.
// Read the latest value on each write so another tab's progress is retained.
EM_JS(void, addPlayTime, (const char* tower, double milliseconds, int flush), {
    const name = UTF8ToString(tower);
    const key = name + '_totalTime';
    let clock = Module['motaClock'];
    if (!clock) {
        clock = Module['motaClock'] = { total: 0, unsent: 0 };
        clock.sync = () => {
            if (!clock.unsent || location.origin !== 'https://h5mota.com') return;
            clock.unsent = 0;
            fetch('/user/totalTime.php', {
                method: 'POST', credentials: 'same-origin', redirect: 'error', keepalive: true,
                body: new URLSearchParams({data: JSON.stringify({[name]: clock.total})})
            }).catch(() => {});
        };
        window.addEventListener('pagehide', clock.sync);
        document.addEventListener('visibilitychange', () => {
            if (document.hidden) clock.sync();
        });
    }
    try {
        const prior = Number(localStorage.getItem(key));
        if (Number.isSafeInteger(prior)) clock.total = Math.max(clock.total, prior);
    } catch (_) {}
    clock.total += milliseconds;
    clock.unsent += milliseconds;
    try {
        localStorage.setItem(key, JSON.stringify(clock.total));
    } catch (_) {}
    if (flush || clock.unsent >= 60000) clock.sync();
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
std::string post(std::string form, const std::string& contentType) {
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
    const std::wstring header =
        L"Content-Type: " +
        std::wstring(contentType.begin(), contentType.end()) + L"\r\n";
    if (!request ||
        !WinHttpSetOption(request.get(), WINHTTP_OPTION_REDIRECT_POLICY,
                          &policy, sizeof(policy)) ||
        !WinHttpSendRequest(request.get(), header.c_str(),
                            static_cast<DWORD>(-1), form.data(), size, size,
                            0) ||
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

std::string post(const std::string& form, const std::string& contentType) {
    std::unique_ptr<CURL, decltype(&curl_easy_cleanup)> request(
        curl_easy_init(), curl_easy_cleanup);
    if (!request) {
        return {};
    }
    std::string response;
    std::unique_ptr<curl_slist, decltype(&curl_slist_free_all)> headers(
        curl_slist_append(nullptr, ("Content-Type: " + contentType).c_str()),
        curl_slist_free_all);
    if (!headers) {
        return {};
    }
    curl_easy_setopt(request.get(), CURLOPT_HTTPHEADER, headers.get());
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
std::string post(const std::string&, const std::string&) {
    return {};
}
#endif

std::future<std::string> pending;
std::vector<std::future<std::string> > starts;

bool inFlight() {
    return pending.valid() && pending.wait_for(std::chrono::seconds(0)) !=
                                  std::future_status::ready;
}
#endif

int reportStart(lua_State* state) {
    const char* name = luaL_checkstring(state, 1);
    const char* platform = luaL_checkstring(state, 2);
    const char* hard = luaL_checkstring(state, 3);
    const std::string contentType =
        std::string("multipart/form-data; boundary=") + Boundary;
    std::string form;
    auto field = [&](const char* key, const char* value) {
        form.append("--")
            .append(Boundary)
            .append("\r\nContent-Disposition: form-data; name=\"")
            .append(key)
            .append("\"\r\n\r\n")
            .append(value)
            .append("\r\n");
    };
    field("type", "people");
    field("name", name);
    field("platform", platform);
    field("hard", hard);
    field("hardCode", "0");
    field("base64", "0");
    form.append("--").append(Boundary).append("--\r\n");
#ifdef __EMSCRIPTEN__
    startPost(form.c_str(), contentType.c_str(), TimeoutMs, 0);
#else
    std::erase_if(starts, [](const auto& job) {
        return job.wait_for(std::chrono::seconds(0)) ==
               std::future_status::ready;
    });
    try {
        starts.emplace_back(
            std::async(std::launch::async, post, std::move(form), contentType));
    } catch (const std::exception&) {
        // Statistics are best effort. Never hold up a new game.
    }
#endif
    return 0;
}

#ifdef __EMSCRIPTEN__
int recordTime(lua_State* state) {
    addPlayTime(luaL_checkstring(state, 1), luaL_checkinteger(state, 2),
                lua_toboolean(state, 3));
    return 0;
}
#endif

int start(lua_State* state) {
    const char* form = luaL_checkstring(state, 1);
#ifdef __EMSCRIPTEN__
    lua_pushboolean(state, startPost(form, FormType, TimeoutMs, 1));
#else
    bool started = false;
    if (!inFlight()) {
        try {
            pending = std::async(std::launch::async, post, std::string(form),
                                 FormType);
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
    static const luaL_Reg functions[] = {{"start", start},
                                         {"poll", poll},
                                         {"reportStart", reportStart},
#ifdef __EMSCRIPTEN__
                                         {"recordTime", recordTime},
#endif
                                         {nullptr, nullptr}};
    luaL_newlib(state, functions);
    return 1;
}
