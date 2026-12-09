// Measures Toffee's PC audio path with Toffee's own code (issue #129).
//
// probe mode: plays a WAV file into a playback device and, at the same time, captures that device
//   - in the device's own mix format, as reference, before any conversion, and
//   - once per gain with Toffee's AudioCapture (src/audio/audio_capture.cpp: WASAPI loopback,
//     24 kHz, 16 bit, stereo, Toffee's gain). Each 10 ms chunk is then encoded with Toffee's
//     IMA ADPCM, as StreamController::audioChunk does, and decoded as the bridge firmware does
//     (both use src/common/ima_adpcm.h).
// adpcm mode: runs a 16-bit stereo WAV file through Toffee's encoder, or an encoder with
//   look-ahead for the same bitstream, and Toffee's decoder.
//
// Built against a Toffee checkout, see CMakeLists.txt and research/toffee-ton.md.

#include "audio/audio_capture.h"
#include "common/com_ptr.h"
#include "common/ima_adpcm.h"

#include <QCoreApplication>
#include <QStringList>
#include <QVariantMap>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <audioclient.h>
#include <mmdeviceapi.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace {

const GUID ClsidEnumerator = {0xBCDE0395, 0xE52F, 0x467C, {0x8E, 0x3D, 0xC4, 0x57, 0x92, 0x91, 0x69, 0x2E}};
const GUID IidEnumerator = {0xA95664D2, 0x9614, 0x4F35, {0xA7, 0x46, 0xDE, 0x8D, 0xB6, 0x36, 0x17, 0xE6}};
const GUID IidAudioClient = {0x1CB9AD4C, 0xDBFA, 0x4C32, {0xB1, 0x78, 0xC2, 0xF5, 0x68, 0xA7, 0x03, 0xB2}};
const GUID IidCaptureClient = {0xC8ADBD64, 0xE71E, 0x48A0, {0xA4, 0xDE, 0x18, 0x5C, 0x39, 0x5C, 0xD3, 0x17}};
const GUID IidRenderClient = {0xF294ACFC, 0x3146, 0x4483, {0xA7, 0xBF, 0xAD, 0xDC, 0xA7, 0xC2, 0x60, 0xE2}};
const GUID IidAudioClient2 = {0x726778CD, 0xF60A, 0x4EDA, {0x82, 0xDE, 0xE4, 0x76, 0x10, 0xCD, 0x78, 0xAA}};

constexpr int ToffeeRate = 24000;
constexpr WORD FormatPcm = 1;
constexpr WORD FormatFloat = 3;
constexpr WORD FormatExtensible = 0xFFFE;

struct Wav {
    WORD tag = FormatPcm; // after resolving WAVE_FORMAT_EXTENSIBLE
    int channels = 0;
    int rate = 0;
    int bits = 0;
    std::vector<uint8_t> data;
};

WORD resolveTag(const uint8_t* fmt, size_t size)
{
    WORD tag;
    std::memcpy(&tag, fmt, 2);
    if (tag == FormatExtensible && size >= 40)
    {
        uint32_t subformat;
        std::memcpy(&subformat, fmt + 24, 4); // first field of the SubFormat GUID
        return WORD(subformat);
    }
    return tag;
}

bool readWav(const std::string& path, Wav& wav)
{
    std::ifstream in(path, std::ios::binary);
    std::vector<uint8_t> file((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (file.size() < 12 || std::memcmp(file.data(), "RIFF", 4) || std::memcmp(file.data() + 8, "WAVE", 4))
        return false;
    bool haveFormat = false;
    for (size_t at = 12; at + 8 <= file.size();)
    {
        uint32_t size;
        std::memcpy(&size, file.data() + at + 4, 4);
        const uint8_t* body = file.data() + at + 8;
        if (at + 8 + size > file.size())
            size = uint32_t(file.size() - at - 8);
        if (!std::memcmp(file.data() + at, "fmt ", 4) && size >= 16)
        {
            wav.tag = resolveTag(body, size);
            wav.channels = body[2] | body[3] << 8;
            std::memcpy(&wav.rate, body + 4, 4);
            wav.bits = body[14] | body[15] << 8;
            haveFormat = true;
        } else if (!std::memcmp(file.data() + at, "data", 4))
            wav.data.assign(body, body + size);
        at += 8 + size + (size & 1);
    }
    return haveFormat && !wav.data.empty();
}

bool writeWav(const std::string& path, WORD tag, int channels, int rate, int bits, const void* data, size_t bytes)
{
    std::ofstream out(path, std::ios::binary);
    const uint32_t blockAlign = uint32_t(channels * bits / 8);
    const uint32_t byteRate = uint32_t(rate) * blockAlign;
    const uint32_t dataSize = uint32_t(bytes);
    const uint32_t riffSize = 36 + dataSize;
    const uint32_t fmtSize = 16;
    const uint16_t ch = uint16_t(channels), align = uint16_t(blockAlign), depth = uint16_t(bits);
    const uint32_t sampleRate = uint32_t(rate);
    out.write("RIFF", 4);
    out.write(reinterpret_cast<const char*>(&riffSize), 4);
    out.write("WAVEfmt ", 8);
    out.write(reinterpret_cast<const char*>(&fmtSize), 4);
    out.write(reinterpret_cast<const char*>(&tag), 2);
    out.write(reinterpret_cast<const char*>(&ch), 2);
    out.write(reinterpret_cast<const char*>(&sampleRate), 4);
    out.write(reinterpret_cast<const char*>(&byteRate), 4);
    out.write(reinterpret_cast<const char*>(&align), 2);
    out.write(reinterpret_cast<const char*>(&depth), 2);
    out.write("data", 4);
    out.write(reinterpret_cast<const char*>(&dataSize), 4);
    out.write(static_cast<const char*>(data), std::streamsize(bytes));
    return bool(out);
}

// The device's shared-mode mix format, as the audio engine reports it.
struct MixFormat {
    std::vector<uint8_t> raw;
    const WAVEFORMATEX* get() const { return reinterpret_cast<const WAVEFORMATEX*>(raw.data()); }
    WORD tag() const { return resolveTag(raw.data(), raw.size()); }
    int channels() const { return get()->nChannels; }
    int rate() const { return int(get()->nSamplesPerSec); }
    int bits() const { return get()->wBitsPerSample; }
    int blockAlign() const { return get()->nBlockAlign; }
};

HRESULT activate(const std::wstring& id, Com<IAudioClient>& client, MixFormat& format)
{
    Com<IMMDeviceEnumerator> enumerator;
    Com<IMMDevice> device;
    HRESULT hr = CoCreateInstance(ClsidEnumerator, nullptr, CLSCTX_ALL, IidEnumerator,
                                  reinterpret_cast<void**>(enumerator.put()));
    if (SUCCEEDED(hr))
        hr = enumerator->GetDevice(id.c_str(), device.put());
    if (SUCCEEDED(hr))
        hr = device->Activate(IidAudioClient, CLSCTX_ALL, nullptr, reinterpret_cast<void**>(client.put()));
    WAVEFORMATEX* mix = nullptr;
    if (SUCCEEDED(hr))
        hr = client->GetMixFormat(&mix);
    if (SUCCEEDED(hr))
    {
        const auto* bytes = reinterpret_cast<const uint8_t*>(mix);
        format.raw.assign(bytes, bytes + sizeof(WAVEFORMATEX) + mix->cbSize);
        CoTaskMemFree(mix);
    }
    return hr;
}

struct Endpoint {
    std::wstring id;
    std::string name;
};

std::vector<Endpoint> endpoints(EDataFlow flow)
{
    constexpr PROPERTYKEY FriendlyName = {{0xa45c254e, 0xdf1c, 0x4efd, {0x80, 0x20, 0x67, 0xd1, 0x46, 0xa8, 0x50, 0xe0}},
                                          14};
    std::vector<Endpoint> result;
    Com<IMMDeviceEnumerator> enumerator;
    Com<IMMDeviceCollection> collection;
    UINT count = 0;
    if (FAILED(CoCreateInstance(ClsidEnumerator, nullptr, CLSCTX_ALL, IidEnumerator,
                                reinterpret_cast<void**>(enumerator.put()))) ||
        FAILED(enumerator->EnumAudioEndpoints(flow, DEVICE_STATE_ACTIVE, collection.put())) ||
        FAILED(collection->GetCount(&count)))
        return result;
    for (UINT i = 0; i < count; ++i)
    {
        Com<IMMDevice> device;
        Com<IPropertyStore> properties;
        LPWSTR id = nullptr;
        if (FAILED(collection->Item(i, device.put())) || FAILED(device->GetId(&id)))
            continue;
        Endpoint endpoint{id, {}};
        CoTaskMemFree(id);
        PROPVARIANT value;
        PropVariantInit(&value);
        if (SUCCEEDED(device->OpenPropertyStore(STGM_READ, properties.put())) &&
            SUCCEEDED(properties->GetValue(FriendlyName, &value)) && value.vt == VT_LPWSTR)
            endpoint.name = QString::fromWCharArray(value.pwszVal).toStdString();
        PropVariantClear(&value);
        result.push_back(endpoint);
    }
    return result;
}

// Capture in the endpoint's mix format, without conversion. On a playback device with loopback:
// what the audio engine mixed. On a recording device in raw mode, where the device supports it:
// the input without the Windows effects (noise suppression, gain control).
class EndpointCapture {
  public:
    MixFormat format;
    std::vector<uint8_t> data;
    unsigned discontinuities = 0;
    unsigned silentPackets = 0;
    bool rawApplied = false;

    EndpointCapture(bool loopback, bool raw) : loopback_(loopback), raw_(raw) {}

    HRESULT start(const std::wstring& id)
    {
        std::atomic<HRESULT> result{S_FALSE};
        thread_ = std::thread([this, id, &result] { run(id, result); });
        while (result == S_FALSE)
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
        if (FAILED(result))
            thread_.join();
        return result;
    }

    void stop()
    {
        stop_ = true;
        if (thread_.joinable())
            thread_.join();
    }

  private:
    bool loopback_;
    bool raw_;
    std::thread thread_;
    std::atomic_bool stop_{false};

    void run(const std::wstring& id, std::atomic<HRESULT>& result)
    {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        {
            Com<IAudioClient> client;
            Com<IAudioCaptureClient> capture;
            HRESULT hr = activate(id, client, format);
            if (SUCCEEDED(hr) && raw_)
            {
                Com<IAudioClient2> client2;
                if (SUCCEEDED(client->QueryInterface(IidAudioClient2, reinterpret_cast<void**>(client2.put()))))
                {
                    AudioClientProperties properties{};
                    properties.cbSize = sizeof(properties);
                    properties.eCategory = AUDIO_STREAM_CATEGORY(0); // AudioCategory_Other
                    properties.Options = AUDCLNT_STREAMOPTIONS_RAW;
                    rawApplied = SUCCEEDED(client2->SetClientProperties(&properties));
                }
                // The mix format can differ in raw mode.
                WAVEFORMATEX* mix = nullptr;
                if (rawApplied && SUCCEEDED(client->GetMixFormat(&mix)))
                {
                    const auto* bytes = reinterpret_cast<const uint8_t*>(mix);
                    format.raw.assign(bytes, bytes + sizeof(WAVEFORMATEX) + mix->cbSize);
                    CoTaskMemFree(mix);
                }
            }
            if (SUCCEEDED(hr))
                hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED, loopback_ ? AUDCLNT_STREAMFLAGS_LOOPBACK : 0,
                                        1000000, 0, format.get(), nullptr);
            if (SUCCEEDED(hr))
                hr = client->GetService(IidCaptureClient, reinterpret_cast<void**>(capture.put()));
            if (SUCCEEDED(hr))
                hr = client->Start();
            result = FAILED(hr) ? hr : S_OK;
            while (SUCCEEDED(hr) && !stop_)
            {
                UINT32 frames = 0;
                while (SUCCEEDED(hr = capture->GetNextPacketSize(&frames)) && frames)
                {
                    BYTE* packet = nullptr;
                    DWORD flags = 0;
                    hr = capture->GetBuffer(&packet, &frames, &flags, nullptr, nullptr);
                    if (FAILED(hr))
                        break;
                    const size_t bytes = size_t(frames) * format.blockAlign();
                    if (flags & AUDCLNT_BUFFERFLAGS_SILENT)
                    {
                        data.insert(data.end(), bytes, 0);
                        ++silentPackets;
                    } else
                        data.insert(data.end(), packet, packet + bytes);
                    if (flags & AUDCLNT_BUFFERFLAGS_DATA_DISCONTINUITY)
                        ++discontinuities;
                    capture->ReleaseBuffer(frames);
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(2));
            }
            if (client.p)
                client->Stop();
        }
        CoUninitialize();
    }
};

// Plays interleaved stereo float samples into a device in its mix format, so the engine does not
// resample on the way in. Returns false when the format or the device does not fit.
bool play(const std::wstring& id, const std::vector<float>& stereo, int rate)
{
    bool ok = false;
    std::thread thread([&] {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        {
            Com<IAudioClient> client;
            Com<IAudioRenderClient> render;
            MixFormat format;
            HRESULT hr = activate(id, client, format);
            if (SUCCEEDED(hr) && (format.rate() != rate || format.tag() != FormatFloat || format.bits() != 32))
            {
                std::fprintf(stderr, "Play: the file must be at the mix rate (%d Hz); mix format must be float32\n",
                             format.rate());
                hr = E_INVALIDARG;
            }
            if (SUCCEEDED(hr))
                hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED, 0, 2000000, 0, format.get(), nullptr);
            UINT32 size = 0;
            if (SUCCEEDED(hr))
                hr = client->GetBufferSize(&size);
            if (SUCCEEDED(hr))
                hr = client->GetService(IidRenderClient, reinterpret_cast<void**>(render.put()));
            const size_t frames = stereo.size() / 2;
            size_t next = 0;
            bool started = false;
            while (SUCCEEDED(hr) && next < frames)
            {
                UINT32 padding = 0;
                hr = client->GetCurrentPadding(&padding);
                const UINT32 room = SUCCEEDED(hr) ? size - padding : 0;
                const UINT32 count = UINT32(std::min<size_t>(room, frames - next));
                if (count)
                {
                    BYTE* buffer = nullptr;
                    hr = render->GetBuffer(count, &buffer);
                    if (FAILED(hr))
                        break;
                    auto* out = reinterpret_cast<float*>(buffer);
                    for (UINT32 f = 0; f < count; ++f)
                        for (int ch = 0; ch < format.channels(); ++ch)
                            out[f * format.channels() + ch] = ch < 2 ? stereo[2 * (next + f) + ch] : 0.0f;
                    hr = render->ReleaseBuffer(count, 0);
                    next += count;
                }
                if (SUCCEEDED(hr) && !started)
                {
                    hr = client->Start();
                    started = true;
                }
                std::this_thread::sleep_for(std::chrono::milliseconds(5));
            }
            UINT32 padding = 1;
            while (SUCCEEDED(hr) && padding)
            {
                hr = client->GetCurrentPadding(&padding);
                std::this_thread::sleep_for(std::chrono::milliseconds(5));
            }
            if (client.p)
                client->Stop();
            ok = SUCCEEDED(hr);
            if (FAILED(hr))
                std::fprintf(stderr, "Play failed (0x%08lx)\n", static_cast<unsigned long>(hr));
        }
        CoUninitialize();
    });
    thread.join();
    return ok;
}

bool toStereoFloat(const Wav& wav, std::vector<float>& stereo)
{
    if (wav.channels < 1 || wav.channels > 2)
        return false;
    const bool isFloat = wav.tag == FormatFloat && wav.bits == 32;
    const bool isPcm16 = wav.tag == FormatPcm && wav.bits == 16;
    if (!isFloat && !isPcm16)
        return false;
    const size_t samples = wav.data.size() / (wav.bits / 8);
    const size_t frames = samples / size_t(wav.channels);
    stereo.resize(frames * 2);
    for (size_t f = 0; f < frames; ++f)
        for (int ch = 0; ch < 2; ++ch)
        {
            const size_t i = f * size_t(wav.channels) + size_t(std::min(ch, wav.channels - 1));
            if (isFloat)
                std::memcpy(&stereo[2 * f + size_t(ch)], wav.data.data() + 4 * i, 4);
            else
            {
                int16_t s;
                std::memcpy(&s, wav.data.data() + 2 * i, 2);
                stereo[2 * f + size_t(ch)] = s / 32768.0f;
            }
        }
    return true;
}

// One Toffee capture at one gain, followed by Toffee's encoder and the firmware's decoder.
struct ToffeeRun {
    double gain = 1.0;
    AudioCapture capture;
    adpcm_channel_t state[2]{}; // StreamController::startAudio starts from zero as well
    QByteArray pcm, adpcm, decoded;
    unsigned rejectedBlocks = 0;
    QStringList failures;

    void add(const QByteArray& chunk)
    {
        uint8_t block[ADPCM_BLOCK_BYTES];
        uint8_t out[AUDIO_CHUNK_BYTES];
        pcm.append(chunk);
        adpcm_encode_block(state, reinterpret_cast<const uint8_t*>(chunk.constData()), block);
        adpcm.append(reinterpret_cast<const char*>(block), sizeof(block));
        if (adpcm_decode_block(block, out))
            decoded.append(reinterpret_cast<const char*>(out), sizeof(out));
        else
            ++rejectedBlocks;
    }
};

// An encoder with look-ahead for the same bitstream: a beam search over the nibbles of one block
// and one channel. Each step tries all 16 nibbles on every kept path, decodes them with Toffee's
// adpcm_decode_nibble and keeps the `width` paths with the smallest squared error so far (one per
// decoder state). Width 1 is a greedy encoder that picks the nibble whose decoded value is closest.
void encodeChannelBeam(adpcm_channel_t& state, const uint8_t* pcm, int channel, size_t width, uint8_t* nibbles)
{
    struct Path {
        adpcm_channel_t state;
        double cost;
        uint32_t parent;
        uint8_t nibble;
    };
    std::vector<Path> paths{{state, 0.0, 0, 0}};
    std::vector<std::vector<std::pair<uint32_t, uint8_t>>> trail(ADPCM_FRAMES);
    std::vector<Path> next;
    for (size_t i = 0; i < ADPCM_FRAMES; ++i)
    {
        const int16_t sample = int16_t(pcm[4 * i + 2 * channel] | pcm[4 * i + 2 * channel + 1] << 8);
        next.clear();
        for (uint32_t p = 0; p < paths.size(); ++p)
            for (uint8_t nibble = 0; nibble < 16; ++nibble)
            {
                adpcm_channel_t s = paths[p].state;
                const double error = double(adpcm_decode_nibble(&s, nibble)) - sample;
                next.push_back({s, paths[p].cost + error * error, p, nibble});
            }
        std::sort(next.begin(), next.end(), [](const Path& a, const Path& b) { return a.cost < b.cost; });
        paths.clear();
        for (const Path& candidate : next)
        {
            bool seen = false;
            for (const Path& kept : paths)
                seen = seen || (kept.state.predictor == candidate.state.predictor &&
                                kept.state.index == candidate.state.index);
            if (seen)
                continue;
            paths.push_back(candidate);
            if (paths.size() == width)
                break;
        }
        trail[i].clear();
        for (const Path& kept : paths)
            trail[i].push_back({kept.parent, kept.nibble});
        for (uint32_t p = 0; p < paths.size(); ++p)
            paths[p].parent = p;
    }
    state = paths[0].state;
    uint32_t at = 0;
    for (size_t i = ADPCM_FRAMES; i-- > 0;)
    {
        nibbles[i] = trail[i][at].second;
        at = trail[i][at].first;
    }
}

void encodeBlockBeam(adpcm_channel_t state[2], const uint8_t* pcm, size_t width, uint8_t* out)
{
    adpcm_write_state(out, &state[0]);
    adpcm_write_state(out + 4, &state[1]);
    uint8_t left[ADPCM_FRAMES], right[ADPCM_FRAMES];
    encodeChannelBeam(state[0], pcm, 0, width, left);
    encodeChannelBeam(state[1], pcm, 1, width, right);
    for (size_t i = 0; i < ADPCM_FRAMES; ++i)
        out[8 + i] = uint8_t(left[i] | right[i] << 4);
}

// encoder: "toffee" (adpcm_encode_block) or "beam<width>". The block layout stays Toffee's at any
// sample rate: 240 stereo frames with the encoder state in front, decoded by adpcm_decode_block.
int adpcmFile(const std::string& in, const std::string& out, const std::string& encoder)
{
    Wav wav;
    if (!readWav(in, wav) || wav.tag != FormatPcm || wav.bits != 16 || wav.channels != 2)
    {
        std::fprintf(stderr, "%s: need a 16-bit stereo PCM WAV file\n", in.c_str());
        return 2;
    }
    const size_t width = encoder.rfind("beam", 0) == 0 ? size_t(std::stoul(encoder.substr(4))) : 0;
    if (encoder != "toffee" && width == 0)
    {
        std::fprintf(stderr, "Unknown encoder %s\n", encoder.c_str());
        return 2;
    }
    adpcm_channel_t state[2]{};
    std::vector<uint8_t> decoded;
    uint8_t block[ADPCM_BLOCK_BYTES];
    uint8_t pcm[AUDIO_CHUNK_BYTES];
    for (size_t at = 0; at + AUDIO_CHUNK_BYTES <= wav.data.size(); at += AUDIO_CHUNK_BYTES)
    {
        if (width)
            encodeBlockBeam(state, wav.data.data() + at, width, block);
        else
            adpcm_encode_block(state, wav.data.data() + at, block);
        if (!adpcm_decode_block(block, pcm))
            return 1;
        decoded.insert(decoded.end(), pcm, pcm + AUDIO_CHUNK_BYTES);
    }
    return writeWav(out, FormatPcm, 2, wav.rate, 16, decoded.data(), decoded.size()) ? 0 : 1;
}

void usage()
{
    std::fprintf(stderr,
                 "toffee_audio_probe --list\n"
                 "toffee_audio_probe --device <name part or id> (--play <file.wav> | --seconds <n>) --out <folder>\n"
                 "                   [--gains 1,2] [--record <recording device name part>] [--no-raw]\n"
                 "                   [--lead-ms 500] [--tail-ms 500]\n"
                 "toffee_audio_probe --adpcm <in.wav> <out.wav> [--encoder toffee|beam<width>]\n");
}

} // namespace

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    const QStringList args = app.arguments();
    auto value = [&](const QString& name, const QString& fallback = {}) {
        const qsizetype at = args.indexOf(name);
        return at >= 0 && at + 1 < args.size() ? args[at + 1] : fallback;
    };
    if (args.contains("--adpcm"))
    {
        const qsizetype at = args.indexOf("--adpcm");
        if (at + 2 >= args.size())
        {
            usage();
            return 2;
        }
        return adpcmFile(args[at + 1].toStdString(), args[at + 2].toStdString(),
                         value("--encoder", "toffee").toStdString());
    }

    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (args.contains("--list"))
    {
        for (const bool playback : {true, false})
        {
            std::printf(playback ? "Playback devices\n" : "Recording devices\n");
            for (const Endpoint& device : endpoints(playback ? eRender : eCapture))
            {
                Com<IAudioClient> client;
                MixFormat format;
                if (SUCCEEDED(activate(device.id, client, format)))
                    std::printf("  %s\n    mix format: %d Hz, %d ch, %d bit %s\n", device.name.c_str(), format.rate(),
                                format.channels(), format.bits(), format.tag() == FormatFloat ? "float" : "integer");
            }
        }
        return 0;
    }

    // Same lookup as toffee-cli --audio-device: endpoint ID, or part of the name.
    const QString wanted = value("--device");
    const QString playPath = value("--play");
    const QString outDir = value("--out");
    const int seconds = value("--seconds", "0").toInt();
    if (wanted.isEmpty() || outDir.isEmpty() || (playPath.isEmpty() == (seconds <= 0)))
    {
        usage();
        return 2;
    }
    QString deviceId, deviceName;
    for (const auto& item : AudioCapture::devices())
    {
        const auto device = item.toMap();
        if (device["id"].toString().compare(wanted, Qt::CaseInsensitive) == 0 ||
            device["name"].toString().contains(wanted, Qt::CaseInsensitive))
        {
            deviceId = device["id"].toString();
            deviceName = device["name"].toString();
            break;
        }
    }
    if (deviceId.isEmpty())
    {
        std::fprintf(stderr, "No playback device matches \"%s\"\n", qPrintable(wanted));
        return 2;
    }
    std::unique_ptr<Endpoint> recordDevice;
    if (const QString name = value("--record"); !name.isEmpty())
    {
        for (const Endpoint& device : endpoints(eCapture))
            if (QString::fromStdString(device.name).contains(name, Qt::CaseInsensitive))
            {
                recordDevice = std::make_unique<Endpoint>(device);
                break;
            }
        if (!recordDevice)
        {
            std::fprintf(stderr, "No recording device matches \"%s\"\n", qPrintable(name));
            return 2;
        }
    }

    Wav wav;
    std::vector<float> source;
    if (!playPath.isEmpty() && (!readWav(playPath.toStdString(), wav) || !toStereoFloat(wav, source)))
    {
        std::fprintf(stderr, "%s: need a mono or stereo WAV file, 16-bit PCM or 32-bit float\n",
                     qPrintable(playPath));
        return 2;
    }
    const int leadMs = value("--lead-ms", "500").toInt();
    const int tailMs = value("--tail-ms", "500").toInt();
    std::vector<float> stereo(size_t(wav.rate) * size_t(leadMs) / 1000 * 2, 0.0f);
    stereo.insert(stereo.end(), source.begin(), source.end());
    stereo.insert(stereo.end(), size_t(wav.rate) * size_t(tailMs) / 1000 * 2, 0.0f);

    std::vector<std::unique_ptr<ToffeeRun>> runs;
    for (const QString& gain : value("--gains", "1").split(','))
    {
        auto run = std::make_unique<ToffeeRun>();
        run->gain = gain.toDouble();
        ToffeeRun* target = run.get();
        QObject::connect(&run->capture, &AudioCapture::chunk, &run->capture,
                         [target](const QByteArray& chunk) { target->add(chunk); }, Qt::DirectConnection);
        QObject::connect(&run->capture, &AudioCapture::failed, &run->capture,
                         [target](const QString& message) { target->failures << message; }, Qt::DirectConnection);
        runs.push_back(std::move(run));
    }

    const std::wstring id = deviceId.toStdWString();
    EndpointCapture reference(true, false);
    // RAW skips the capture effects (noise suppression, AGC) where the driver allows it.
    EndpointCapture recording(false, !args.contains("--no-raw"));
    HRESULT hr = reference.start(id);
    if (SUCCEEDED(hr) && recordDevice)
        hr = recording.start(recordDevice->id);
    if (FAILED(hr))
    {
        std::fprintf(stderr, "Capture failed (0x%08lx)\n", static_cast<unsigned long>(hr));
        reference.stop();
        return 1;
    }
    for (auto& run : runs)
    {
        run->capture.setGain(run->gain);
        run->capture.setDeviceId(deviceId);
        run->capture.start();
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(500));
    bool played = true;
    if (seconds > 0)
        std::this_thread::sleep_for(std::chrono::seconds(seconds));
    else
        played = play(id, stereo, wav.rate);
    std::this_thread::sleep_for(std::chrono::milliseconds(300));
    for (auto& run : runs)
        run->capture.stop();
    reference.stop();
    recording.stop();
    if (!played)
        return 1;

    const std::string dir = outDir.toStdString();
    std::error_code dirError;
    std::filesystem::create_directories(std::filesystem::path(outDir.toStdWString()), dirError);
    if (dirError)
    {
        std::fprintf(stderr, "%s: %s\n", dir.c_str(), dirError.message().c_str());
        return 1;
    }
    const MixFormat& mix = reference.format;
    writeWav(dir + "/reference.wav", mix.tag(), mix.channels(), mix.rate(), mix.bits(), reference.data.data(),
             reference.data.size());
    std::string json = "{\n  \"toffee_commit\": \"" TOFFEE_COMMIT "\",\n";
    json += "  \"device\": \"" + deviceName.toStdString() + "\",\n";
    if (recordDevice)
    {
        const MixFormat& rec = recording.format;
        writeWav(dir + "/recording.wav", rec.tag(), rec.channels(), rec.rate(), rec.bits(), recording.data.data(),
                 recording.data.size());
        json += "  \"recording_device\": \"" + recordDevice->name + "\", \"recording_rate\": " +
                std::to_string(rec.rate()) + ", \"recording_channels\": " + std::to_string(rec.channels()) +
                ", \"recording_raw\": " + (recording.rawApplied ? "true" : "false") +
                ", \"recording_discontinuities\": " + std::to_string(recording.discontinuities) + ",\n";
    }
    json += "  \"mix_rate\": " + std::to_string(mix.rate()) + ", \"mix_channels\": " +
            std::to_string(mix.channels()) + ", \"mix_bits\": " + std::to_string(mix.bits()) +
            ", \"mix_float\": " + (mix.tag() == FormatFloat ? "true" : "false") + ",\n";
    json += "  \"reference_discontinuities\": " + std::to_string(reference.discontinuities) +
            ", \"reference_silent_packets\": " + std::to_string(reference.silentPackets) + ",\n  \"runs\": [\n";
    for (size_t i = 0; i < runs.size(); ++i)
    {
        const ToffeeRun& run = *runs[i];
        const std::string name = "toffee_gain" + std::to_string(int(std::lround(run.gain * 100)));
        writeWav(dir + "/" + name + "_capture.wav", FormatPcm, 2, ToffeeRate, 16, run.pcm.constData(),
                 size_t(run.pcm.size()));
        writeWav(dir + "/" + name + "_decoded.wav", FormatPcm, 2, ToffeeRate, 16, run.decoded.constData(),
                 size_t(run.decoded.size()));
        std::ofstream(dir + "/" + name + ".adpcm", std::ios::binary)
            .write(run.adpcm.constData(), run.adpcm.size());
        json += "    {\"name\": \"" + name + "\", \"gain\": " + std::to_string(run.gain) +
                ", \"chunks\": " + std::to_string(run.pcm.size() / int(AUDIO_CHUNK_BYTES)) +
                ", \"rejected_blocks\": " + std::to_string(run.rejectedBlocks) +
                ", \"failures\": " + std::to_string(run.failures.size()) + "}" +
                (i + 1 < runs.size() ? ",\n" : "\n");
        for (const QString& failure : run.failures)
            std::fprintf(stderr, "%s: %s\n", name.c_str(), qPrintable(failure));
    }
    json += "  ]\n}\n";
    std::ofstream(dir + "/probe.json") << json;
    std::printf("%s", json.c_str());
    return 0;
}
