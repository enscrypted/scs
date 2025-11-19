using UnityEngine;
using System.Collections;

namespace SCS.Core
{
    public class AudioManager : MonoBehaviour
    {
        // Configuration
        private const int SAMPLE_RATE = 16000;
        private const int BUFFER_LENGTH_SECONDS = 30;
        private const int INFERENCE_WINDOW_SECONDS = 5;
        private const int INFERENCE_INTERVAL_MS = 500;

        // Ring Buffer
        private float[] _ringBuffer;
        private int _writeHead;

        // USB Audio Source (Placeholder for Android.Hardware.Usb)
        private AudioSource _micSource;

        void Start()
        {
            InitializeRingBuffer();
            StartMicrophone();
            StartCoroutine(InferenceLoop());
        }

        private void InitializeRingBuffer()
        {
            _ringBuffer = new float[SAMPLE_RATE * BUFFER_LENGTH_SECONDS];
            _writeHead = 0;
        }

        private void StartMicrophone()
        {
            // TODO: Implement USB Audio input via Android.Hardware.Usb
            // For now, use Unity's default microphone for testing
            if (Microphone.devices.Length > 0)
            {
                _micSource = GetComponent<AudioSource>();
                _micSource.clip = Microphone.Start(null, true, 1, SAMPLE_RATE);
                _micSource.loop = true;
                while (!(Microphone.GetPosition(null) > 0)) { }
                _micSource.Play();
            }
            else
            {
                Debug.LogError("No microphone found!");
            }
        }

        private IEnumerator InferenceLoop()
        {
            while (true)
            {
                yield return new WaitForSeconds(INFERENCE_INTERVAL_MS / 1000f);
                ProcessAudio();
            }
        }

        private void ProcessAudio()
        {
            // TODO: Capture audio from _micSource and write to _ringBuffer
            // TODO: Extract last 5 seconds from _ringBuffer
            // TODO: Send to InferenceEngine
            Debug.Log("Processing Audio Chunk...");
        }

        public float[] GetLastSeconds(int seconds)
        {
            // TODO: Return circular buffer slice
            return new float[SAMPLE_RATE * seconds];
        }
    }
}
