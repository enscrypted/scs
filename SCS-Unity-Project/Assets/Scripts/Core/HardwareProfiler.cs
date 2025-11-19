using UnityEngine;

namespace SCS.Core
{
    public enum HardwareTier
    {
        Tier1_Base,       // S23/S24 Base (8GB RAM)
        Tier2_Performance,// S24 Ultra / S25 Base (12GB RAM)
        Tier3_Elite       // S25 Ultra (Snapdragon 8 Elite + 12/16GB RAM)
    }

    public static class HardwareProfiler
    {
        public static HardwareTier GetHardwareTier()
        {
            int systemMemory = SystemInfo.systemMemorySize; // In MB
            string processorType = SystemInfo.processorType;

            // Tier 3: S25 Ultra (Snapdragon 8 Elite + >11GB RAM)
            // Note: "Snapdragon 8 Elite" string is hypothetical, adjust based on actual device string
            if (systemMemory > 11000 && (processorType.Contains("Snapdragon 8 Elite") || processorType.Contains("Gen 4")))
            {
                return HardwareTier.Tier3_Elite;
            }

            // Tier 2: S24 Ultra / S25 Base (>11GB RAM)
            if (systemMemory > 11000)
            {
                return HardwareTier.Tier2_Performance;
            }

            // Tier 1: Fallback
            return HardwareTier.Tier1_Base;
        }

        public static int GetTargetTrackingFPS(HardwareTier tier)
        {
            switch (tier)
            {
                case HardwareTier.Tier3_Elite: return 60;
                case HardwareTier.Tier2_Performance: return 30;
                default: return 15;
            }
        }
    }
}
