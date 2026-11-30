// SPDX-License-Identifier: GPL-3.0-or-later

// Catch2 test for the test suite of Lichii (zortos293/Lichii): does UDPClient release the input
// of a DSU server that goes away? Reproduction for issue #68, written against Lichii nx2 0153113,
// which has the same input code as build 410. The fake server follows FakeCemuhookServer in
// Lichii's src/tests/input_common/calibration_configuration_job.cpp.
// How to build and run it: research/lichii-local-build.md.

#include <array>
#include <chrono>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <boost/asio.hpp>
#include <catch2/catch_test_macros.hpp>
#include <fmt/format.h>

#include "common/input.h"
#include "common/param_package.h"
#include "common/settings.h"
#include "common/uuid.h"
#include "input_common/drivers/udp_client.h"
#include "input_common/helpers/udp_protocol.h"
#include "input_common/input_poller.h"

namespace {

namespace CemuhookUDP = InputCommon::CemuhookUDP;

// UDPClient::PadButton and PadAxes are private
constexpr int ButtonCircle = 0x2000;
constexpr int ButtonTouch1 = 0x10000;
constexpr int AxisLeftStickX = 0;

// Answers every pad data request with one packet in which pad 0 holds Circle, holds the left
// stick to the right, turns at 90 deg/s and touches the screen, or with pad 0 at rest if hold
// is false. Stop() makes it go silent, like a server that crashed or lost the network.
class HoldingCemuhookServer {
public:
    explicit HoldingCemuhookServer(u16 port_ = 0, bool hold_ = true)
        : socket(io_context,
                 boost::asio::ip::udp::endpoint(boost::asio::ip::address_v4::loopback(), port_)),
          port(socket.local_endpoint().port()), hold(hold_) {
        handler = std::jthread([this](std::stop_token stoken) { Serve(stoken); });
    }

    ~HoldingCemuhookServer() {
        Stop();
    }

    u16 GetPort() const {
        return port;
    }

    void Stop() {
        if (stopped) {
            return;
        }
        stopped = true;
        boost::system::error_code error_code;
        socket.shutdown(boost::asio::socket_base::shutdown_both, error_code);
        socket.close(error_code);
        handler.request_stop();
        handler.join();
    }

private:
    void Serve(std::stop_token stoken) {
        constexpr size_t HeaderSize = sizeof(CemuhookUDP::Header);
        constexpr size_t PadDataSize =
            sizeof(CemuhookUDP::Message<CemuhookUDP::Response::PadData>);
        u32 packet_counter = 0;
        while (!stoken.stop_requested()) {
            boost::asio::ip::udp::endpoint sender_endpoint;
            boost::system::error_code error_code;
            const auto received_size = socket.receive_from(boost::asio::buffer(receive_buffer),
                                                           sender_endpoint, 0, error_code);
            if (error_code || received_size < HeaderSize) {
                continue;
            }
            CemuhookUDP::Header header{};
            std::memcpy(&header, receive_buffer.data(), HeaderSize);
            if (header.type != CemuhookUDP::Type::PadData) {
                continue;
            }
            CemuhookUDP::Response::PadData pad_data{};
            pad_data.packet_counter = ++packet_counter;
            pad_data.left_stick_x = 127;
            pad_data.left_stick_y = 127;
            pad_data.right_stick_x = 127;
            pad_data.right_stick_y = 127;
            pad_data.accel.y = -1.0f;
            if (hold) {
                pad_data.digital_button = 1U << 13; // Circle
                pad_data.left_stick_x = 255;
                pad_data.touch[0] = {.is_active = 1, .id = 0, .x = 950, .y = 450};
                pad_data.gyro.pitch = 90.0f;
            }
            const auto pad_message =
                CemuhookUDP::CreateMessage(CemuhookUDP::SERVER_MAGIC, pad_data, 0);
            std::memcpy(send_buffer.data(), &pad_message, PadDataSize);
            socket.send_to(boost::asio::buffer(send_buffer, PadDataSize), sender_endpoint, 0,
                           error_code);
        }
    }

    boost::asio::io_context io_context;
    boost::asio::ip::udp::socket socket;
    u16 port;
    bool hold;
    bool stopped = false;
    std::array<u8, CemuhookUDP::MAX_PACKET_SIZE> send_buffer{};
    std::array<u8, CemuhookUDP::MAX_PACKET_SIZE> receive_buffer{};
    std::jthread handler;
};

// Records the last status an input device reported, as EmulatedController would see it.
class StatusProbe {
public:
    StatusProbe(InputCommon::InputFactory& factory, const std::string& params)
        : device{factory.Create(Common::ParamPackage{params})} {
        device->SetCallback({.on_change = [this](const Common::Input::CallbackStatus& status) {
            std::scoped_lock lock{mutex};
            last = status;
            ++count;
        }});
    }

    Common::Input::CallbackStatus Last() {
        std::scoped_lock lock{mutex};
        return last;
    }

    std::size_t Count() {
        std::scoped_lock lock{mutex};
        return count;
    }

private:
    std::unique_ptr<Common::Input::InputDevice> device;
    std::mutex mutex;
    Common::Input::CallbackStatus last{};
    std::size_t count = 0;
};

class UdpSettingsGuard {
public:
    explicit UdpSettingsGuard(u16 port)
        : previous_servers{Settings::values.udp_input_servers.GetValue()},
          previous_touch_device{Settings::values.touch_device.GetValue()} {
        Settings::values.udp_input_servers.SetValue(fmt::format("127.0.0.1:{}", port));
        Settings::values.touch_device.SetValue("min_x:100,min_y:50,max_x:1800,max_y:850");
    }

    ~UdpSettingsGuard() {
        Settings::values.udp_input_servers.SetValue(previous_servers);
        Settings::values.touch_device.SetValue(previous_touch_device);
    }

private:
    std::string previous_servers;
    std::string previous_touch_device;
};

// Everything one DSU pad sends, read through the same pollers EmulatedController and
// EmulatedConsole create from a profile.
struct HeldPad {
    explicit HeldPad(u16 port)
        : udp_client{std::make_shared<CemuhookUDP::UDPClient>("cemuhookudp")},
          factory{udp_client},
          pad{.guid = Common::UUID{"00000000-0000-0000-0000-00007f000001"},
              .port = port,
              .pad = 0},
          device_params{fmt::format("engine:cemuhookudp,guid:{},port:{},pad:0",
                                    pad.guid.RawString(), port)},
          button{factory, fmt::format("{},button:{}", device_params, ButtonCircle)},
          stick{factory, fmt::format("{},axis_x:{},axis_y:1,deadzone:0,range:1", device_params,
                                     AxisLeftStickX)},
          motion{factory, fmt::format("{},motion:0", device_params)},
          console_touch{factory,
                        fmt::format("engine:cemuhookudp,axis_x:17,axis_y:18,button:{}",
                                    ButtonTouch1)} {}

    bool WaitUntilHeld() {
        // UDPClient sends its first request 3 s after it starts. console_touch is only pressed
        // with zortos293/Lichii#2681, so it isn't waited for.
        for (int i = 0; i < 100; ++i) {
            if (button.Last().button_status.value) {
                return true;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(100));
        }
        return false;
    }

    void CheckReleased() {
        // Engine state, which the pollers read again on ForceUpdate
        CHECK_FALSE(udp_client->GetButton(pad, ButtonCircle));
        CHECK(udp_client->GetAxis(pad, AxisLeftStickX) == 0.0f);
        CHECK_FALSE(udp_client->GetButton(pad, ButtonTouch1));
        CHECK(udp_client->GetMotion(pad, 0).gyro_x == 0.0f);
        const PadIdentifier console_touch_identifier{};
        CHECK_FALSE(udp_client->GetButton(console_touch_identifier, ButtonTouch1));
        // Last status the emulated controller and console received
        CHECK_FALSE(button.Last().button_status.value);
        CHECK(stick.Last().stick_status.x.raw_value == 0.0f);
        CHECK(motion.Last().motion_status.gyro.x.raw_value == 0.0f);
        CHECK_FALSE(console_touch.Last().touch_status.pressed.value);
    }

    std::shared_ptr<CemuhookUDP::UDPClient> udp_client;
    InputCommon::InputFactory factory;
    PadIdentifier pad;
    std::string device_params;
    StatusProbe button;
    StatusProbe stick;
    StatusProbe motion;
    StatusProbe console_touch;
};

} // namespace

TEST_CASE("UDPClient releases the input of a server that went silent", "[udp_release]") {
    HoldingCemuhookServer server;
    UdpSettingsGuard settings{server.GetPort()};
    HeldPad held{server.GetPort()};
    REQUIRE(held.WaitUntilHeld());

    server.Stop();
    const auto updates_before = held.button.Count();
    // More than two request periods of 3 s without an answer
    std::this_thread::sleep_for(std::chrono::seconds(7));

    INFO("button updates after the server stopped: " << held.button.Count() - updates_before);
    held.CheckReleased();
}

TEST_CASE("UDPClient releases the input of a server removed by ReloadSockets", "[udp_release]") {
    HoldingCemuhookServer server;
    UdpSettingsGuard settings{server.GetPort()};
    HeldPad held{server.GetPort()};
    REQUIRE(held.WaitUntilHeld());

    Settings::values.udp_input_servers.SetValue("");
    held.udp_client->ReloadSockets();

    held.CheckReleased();
}

// Today's way out: the next packet of the same server overwrites the stale values.
TEST_CASE("UDPClient takes the input of a restarted server", "[udp_release]") {
    auto server = std::make_unique<HoldingCemuhookServer>();
    const u16 port = server->GetPort();
    UdpSettingsGuard settings{port};
    HeldPad held{port};
    REQUIRE(held.WaitUntilHeld());

    server.reset();
    HoldingCemuhookServer restarted{port, false};
    // The client asks again within 3 s. Its first answer can be dropped as stale if its packet
    // counter matches the old server's last one.
    std::this_thread::sleep_for(std::chrono::seconds(8));

    held.CheckReleased();
}
