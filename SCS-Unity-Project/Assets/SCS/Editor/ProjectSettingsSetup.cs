using System;
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEditor.Build;
using UnityEngine;
using UnityEngine.Rendering;

namespace SCS.Editor
{
    /// <summary>
    /// Applies the reviewed first-open project settings listed in SCS-Unity-Project/AGENTS.md.
    /// Vendor-specific steps (for example XREAL) live in their own editor assemblies, compile only
    /// when the vendor SDK is present, and register themselves through <see cref="RegisterStep"/>.
    /// Batchmode (Editor closed):
    ///   Unity -batchmode -quit -projectPath SCS-Unity-Project -buildTarget Android
    ///         -executeMethod SCS.Editor.ProjectSettingsSetup.Apply -logFile -
    /// </summary>
    public static class ProjectSettingsSetup
    {
        const string ApplicationId = "io.github.enscrypted.scs";
        const string GradlePropertiesTemplatePath = "Assets/Plugins/Android/gradleTemplate.properties";

        static readonly List<Action> s_ExtraSteps = new List<Action>();

        /// <summary>Registers an additional settings step (called from [InitializeOnLoad] code).</summary>
        public static void RegisterStep(Action step)
        {
            if (step != null && !s_ExtraSteps.Contains(step))
                s_ExtraSteps.Add(step);
        }

        [MenuItem("SCS/Apply Project Settings")]
        public static void Apply()
        {
            EditorSettings.serializationMode = SerializationMode.ForceText;
            VersionControlSettings.mode = "Visible Meta Files";

            var android = NamedBuildTarget.Android;
            PlayerSettings.companyName = "enscrypted";
            PlayerSettings.productName = "SCS";
            PlayerSettings.SetApplicationIdentifier(android, ApplicationId);
            PlayerSettings.SetScriptingBackend(android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.OpenGLES3 });
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            // The XREAL SDK talks to the glasses over a socket on their USB-Ethernet link, and Android
            // refuses sockets to apps without INTERNET. XREAL's AARs do not declare it and Unity adds it
            // only to Development Builds (aapt2, 2026-12-28), so require it for every build. Root
            // AGENTS.md constraint 1 allows the permission; the app still sends nothing off the device.
            PlayerSettings.Android.forceInternetPermission = true;
            // XR Plug-in Management's project validation rule: without it the main camera can render
            // head-locked when the app loses focus (for example when a system menu opens).
            PlayerSettings.runInBackground = true;
            // The XREAL SDK's build preprocessor forces Activity (not GameActivity) on every build;
            // setting it here keeps the committed settings equal to what builds use.
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            EnableCustomGradlePropertiesTemplate();

            if (s_ExtraSteps.Count == 0)
                Debug.LogWarning("[SCS] No vendor settings steps registered (is the XREAL SDK embedded?).");
            foreach (var step in s_ExtraSteps)
                step();

            AssetDatabase.SaveAssets();
            Debug.Log("[SCS] Project settings applied.");
        }

        /// <summary>
        /// Turns on Publishing Settings > Custom Gradle Properties Template so the Android build uses
        /// <see cref="GradlePropertiesTemplatePath"/> (it adds android.uniquePackageNames=false for the
        /// XREAL AARs; DEV_SETUP.md). Unity 6000.0 has no public API for this toggle, so the serialized
        /// PlayerSettings field is set directly.
        /// </summary>
        static void EnableCustomGradlePropertiesTemplate()
        {
            if (!File.Exists(GradlePropertiesTemplatePath))
            {
                Debug.LogError($"[SCS] {GradlePropertiesTemplatePath} is missing; Custom Gradle Properties Template not enabled.");
                return;
            }

            var assets = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset");
            if (assets.Length == 0)
            {
                Debug.LogError("[SCS] Could not load ProjectSettings.asset; Custom Gradle Properties Template not enabled.");
                return;
            }

            var playerSettings = new SerializedObject(assets[0]);
            var toggle = playerSettings.FindProperty("useCustomGradlePropertiesTemplate");
            if (toggle == null)
            {
                Debug.LogError("[SCS] PlayerSettings has no useCustomGradlePropertiesTemplate field; enable the template by hand.");
                return;
            }

            if (toggle.propertyType == SerializedPropertyType.Boolean)
                toggle.boolValue = true;
            else
                toggle.intValue = 1;
            playerSettings.ApplyModifiedPropertiesWithoutUndo();
        }
    }
}
