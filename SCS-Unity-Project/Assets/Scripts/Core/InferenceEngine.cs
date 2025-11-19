using UnityEngine;
using System.Runtime.InteropServices;

namespace SCS.Core
{
    public class InferenceEngine : MonoBehaviour
    {
        // Native Plugin Import
        [DllImport("whisper")]
        private static extern System.IntPtr whisper_init(string modelPath);

        [DllImport("whisper")]
        private static extern void whisper_free(System.IntPtr context);

        [DllImport("whisper")]
        private static extern System.IntPtr whisper_full(System.IntPtr context, float[] samples, int n_samples);

        private System.IntPtr _whisperContext;
        private string _modelPath;

        void Start()
        {
            HardwareTier tier = HardwareProfiler.GetHardwareTier();
            Debug.Log($"Detected Hardware Tier: {tier}");
            
            _modelPath = ModelLoader.GetModelPath(tier);
            LoadModel();
        }

        private void LoadModel()
        {
            // TODO: Handle Android file access (copy from StreamingAssets to persistentDataPath if needed)
            Debug.Log($"Loading Whisper model from: {_modelPath}");
            // _whisperContext = whisper_init(_modelPath); // Uncomment when lib is ready
        }

        public string Transcribe(float[] audioData)
        {
            if (_whisperContext == System.IntPtr.Zero)
            {
                Debug.LogWarning("Whisper context not initialized.");
                return "";
            }

            // TODO: Call whisper_full and marshal result back to string
            return "Transcribed Text Placeholder";
        }

        void OnDestroy()
        {
            if (_whisperContext != System.IntPtr.Zero)
            {
                // whisper_free(_whisperContext);
            }
        }
    }
}
