# Spatial Captioning System (SCS) v2.0

**SCS** is an open-source, privacy-first spatial captioning system designed for the Samsung Galaxy S25 Ultra and XREAL Air 2 Ultra glasses. It provides real-time, spatially anchored subtitles for face-to-face conversations, running entirely offline on the device's NPU.

## Features

*   **100% Offline:** No cloud dependencies. All processing happens on the Galaxy S25 Ultra's Snapdragon 8 Elite NPU.
*   **Adaptive Tiering:** Automatically scales performance (Model Size, Tracking FPS) based on detected hardware (S25 Ultra vs S24/S23).
*   **Spatial Anchoring:** Subtitles are anchored to the speaker's face in 3D space using SLAM and Face Mesh tracking.
*   **Ultra-Low Latency:** <300ms glass-to-glass latency using a custom sliding ring buffer and INT4 NPU acceleration.
*   **Privacy First:** Zero data egress. Ideal for secure environments.
*   **Translation:** (Planned) Real-time translation using NLLB-200.

## Hardware Requirements

*   **Compute:** Samsung Galaxy S25 Ultra (Snapdragon 8 Elite) - *Recommended for Tier 3 Performance*
*   **Display:** XREAL Air 2 Ultra (with 6DoF tracking)
*   **Audio:** Rode Wireless Micro (USB-C)
*   **Connectivity:** Viture USB-C XR Adapter

## Getting Started

See [DEV_SETUP.md](DEV_SETUP.md) for instructions on setting up your development environment on Ubuntu.

## Architecture

See [TECHNICAL_DESIGN.md](TECHNICAL_DESIGN.md) for a deep dive into the system architecture, including the "Hearing", "Seeing", and "Rendering" pipelines.

## License

This project is licensed under the GNU General Public License v3.0 (GPL-3.0) - see the [LICENSE](LICENSE) file for details.
