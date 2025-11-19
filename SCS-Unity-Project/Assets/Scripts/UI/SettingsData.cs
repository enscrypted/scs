using System;
using UnityEngine;

namespace SCS.UI
{
    public enum AnchorMode
    {
        Spatial = 0,
        HUD = 1
    }

    [Serializable]
    public class SettingsData
    {
        public AnchorMode AnchorMode = AnchorMode.Spatial;
        public bool EnableTranslation = false;
        public Color[] SpeakerColors = new Color[4] 
        { 
            Color.white,    // Speaker 1
            Color.cyan,     // Speaker 2
            Color.yellow,   // Speaker 3
            Color.green     // Speaker 4
        };
        public float SubtitleSize = 1.0f;
    }
}
