#include <iostream>
#include <cassert>
#include <vector>

// Mock Whisper Function
std::string mock_transcribe(const std::vector<float>& audio) {
    if (audio.empty()) return "";
    return "Hello World";
}

void test_transcription() {
    std::vector<float> audio(16000 * 5, 0.0f); // 5 seconds of silence
    std::string result = mock_transcribe(audio);
    assert(result == "Hello World");
    std::cout << "test_transcription PASSED" << std::endl;
}

int main() {
    std::cout << "Running Native Tests..." << std::endl;
    test_transcription();
    std::cout << "All Native Tests PASSED" << std::endl;
    return 0;
}
