using UnityEngine;

namespace SCS.UI
{
    public class UIManager : MonoBehaviour
    {
        public SettingsData CurrentSettings;

        void Start()
        {
            LoadSettings();
        }

        public void LoadSettings()
        {
            // TODO: Load from PlayerPrefs or JSON
            CurrentSettings = new SettingsData();
            ApplySettings();
        }

        public void SaveSettings()
        {
            // TODO: Save to PlayerPrefs or JSON
        }

        private void ApplySettings()
        {
            Debug.Log($"Applying Settings: AnchorMode={CurrentSettings.AnchorMode}, Translate={CurrentSettings.EnableTranslation}");
            for (int i = 0; i < CurrentSettings.SpeakerColors.Length; i++)
            {
                Debug.Log($"Speaker {i+1} Color: {CurrentSettings.SpeakerColors[i]}");
            }
            // TODO: Propagate settings to other systems
        }

        // UI Callbacks
        public void OnAnchorModeChanged(int modeIndex)
        {
            CurrentSettings.AnchorMode = (AnchorMode)modeIndex;
            SaveSettings();
        }

        public void OnTranslationToggled(bool enabled)
        {
            CurrentSettings.EnableTranslation = enabled;
            SaveSettings();
        }

        public void SetSpeakerColor(int speakerIndex, Color color)
        {
            if (speakerIndex >= 0 && speakerIndex < CurrentSettings.SpeakerColors.Length)
            {
                CurrentSettings.SpeakerColors[speakerIndex] = color;
                SaveSettings();
            }
        }
    }
}
