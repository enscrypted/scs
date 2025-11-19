using UnityEngine;
using System.IO;

namespace SCS.Core
{
    public static class ModelLoader
    {
        public static string GetModelPath(HardwareTier tier)
        {
            string modelName;

            switch (tier)
            {
                case HardwareTier.Tier3_Elite:
                    modelName = "whisper-medium-q4.bin";
                    break;
                case HardwareTier.Tier2_Performance:
                    modelName = "whisper-small-q5.bin";
                    break;
                default:
                    modelName = "whisper-base-q5.bin";
                    break;
            }

            return Path.Combine(Application.streamingAssetsPath, "Models", modelName);
        }
    }
}
