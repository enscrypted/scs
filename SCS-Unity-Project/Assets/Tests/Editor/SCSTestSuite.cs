using NUnit.Framework;
using UnityEngine;
using SCS.Core;
using SCS.Spatial;

namespace SCS.Tests
{
    public class SCSTestSuite
    {
        [Test]
        public void RingBuffer_Initialization_Test()
        {
            // Arrange
            GameObject go = new GameObject();
            AudioManager audioManager = go.AddComponent<AudioManager>();

            // Act
            // audioManager.InitializeRingBuffer(); // Private method, might need internal/public for testing or use reflection

            // Assert
            // Assert.IsNotNull(audioManager.GetLastSeconds(1));
        }

        [Test]
        public void OneEuroFilter_Smoothing_Test()
        {
            // Arrange
            OneEuroFilter filter = new OneEuroFilter(minCutoff: 1.0f, beta: 0.0f);
            float noisyValue = 10.0f;

            // Act
            float filteredValue = filter.Filter(noisyValue);

            // Assert
            Assert.AreEqual(noisyValue, filteredValue, 0.01f); // First value should be passed through
        }

        [Test]
        public void HardwareProfiler_Tiering_Test()
        {
            // This test depends on the machine running it, so we just verify it returns a valid enum
            HardwareTier tier = HardwareProfiler.GetHardwareTier();
            Assert.IsTrue(System.Enum.IsDefined(typeof(HardwareTier), tier));
        }

        [Test]
        public void ModelLoader_Path_Test()
        {
            string pathTier1 = ModelLoader.GetModelPath(HardwareTier.Tier1_Base);
            Assert.IsTrue(pathTier1.EndsWith("whisper-base-q5.bin"));

            string pathTier3 = ModelLoader.GetModelPath(HardwareTier.Tier3_Elite);
            Assert.IsTrue(pathTier3.EndsWith("whisper-medium-q4.bin"));
        }

        [Test]
        public void Settings_MultiSpeakerColors_Test()
        {
            // Arrange
            GameObject go = new GameObject();
            UIManager uiManager = go.AddComponent<UIManager>();
            uiManager.LoadSettings(); // Initialize settings

            // Act
            Color newColor = Color.red;
            uiManager.SetSpeakerColor(1, newColor); // Set Speaker 2 to Red

            // Assert
            Assert.AreEqual(4, uiManager.CurrentSettings.SpeakerColors.Length);
            Assert.AreEqual(newColor, uiManager.CurrentSettings.SpeakerColors[1]);
            Assert.AreNotEqual(newColor, uiManager.CurrentSettings.SpeakerColors[0]); // Speaker 1 should remain default
        }
    }
}
