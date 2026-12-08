// hello-yocto.cpp — A simple C++ service for our custom Yocto image.
//
// Demonstrates:
//   1. A real compiled binary running on a Yocto-built Linux
//   2. Signal handling for graceful shutdown
//   3. Periodic "heartbeat" loop (like a real embedded service)

#include <atomic>
#include <chrono>
#include <csignal>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <thread>
#include <fstream>

static std::atomic<bool> g_running{true};

void handle_signal(int sig) {
    std::cout << "[hello-yocto] Received signal " << sig << ", shutting down..." << std::endl;
    g_running.store(false);
}

std::string get_timestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::ostringstream oss;
    oss << std::put_time(std::localtime(&time_t_now), "%Y-%m-%d %H:%M:%S");
    return oss.str();
}

std::string get_kernel_version() {
    std::ifstream f("/proc/version");
    std::string line;
    if (f.is_open() && std::getline(f, line)) {
        // Extract just "Linux version X.Y.Z"
        auto pos = line.find(' ', 14);  // after "Linux version "
        if (pos != std::string::npos) {
            return line.substr(0, pos);
        }
        return line;
    }
    return "unknown";
}

int main() {
    std::signal(SIGINT, handle_signal);
    std::signal(SIGTERM, handle_signal);

    std::cout << "============================================" << std::endl;
    std::cout << "  hello-yocto v1.0.0" << std::endl;
    std::cout << "  Custom Yocto Demo Service" << std::endl;
    std::cout << "  Kernel: " << get_kernel_version() << std::endl;
    std::cout << "  Built with: Yocto Project (BitBake + OE-Core)" << std::endl;
    std::cout << "============================================" << std::endl;
    std::cout << std::endl;

    int heartbeat = 0;
    while (g_running.load()) {
        ++heartbeat;
        std::cout << "[" << get_timestamp() << "] heartbeat #" << heartbeat
                  << " — service running OK" << std::endl;
        std::this_thread::sleep_for(std::chrono::seconds(5));
    }

    std::cout << "[hello-yocto] Clean shutdown after " << heartbeat
              << " heartbeats." << std::endl;
    return 0;
}
