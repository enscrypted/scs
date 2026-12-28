using SCS.Core.Versioning;
using UnityEngine;

namespace SCS.Runtime.Diagnostics
{
    /// <summary>
    /// The app's own version, the Unity version and the platform, read from <see cref="Application"/>.
    /// Main thread only, like every Unity API. The versions are parsed on every read (allocating), so read them
    /// once and keep the result; never call them from Update-family methods.
    /// </summary>
    public static class RuntimeInfo
    {
        /// <summary>The app version (Player Settings bundle version), or default if it is not a valid <see cref="ProductVersion"/>.</summary>
        public static ProductVersion AppVersion => ParseOrDefault(Application.version);

        /// <summary>The Unity editor or player version, for example <c>6000.0.85f2</c>.</summary>
        public static ProductVersion UnityVersion => ParseOrDefault(Application.unityVersion);

        /// <summary>The runtime platform name, for example <c>Android</c> or <c>OSXEditor</c>.</summary>
        public static string Platform => Application.platform.ToString();

        static ProductVersion ParseOrDefault(string text)
        {
            ProductVersion.TryParse(text, out var version);
            return version;
        }
    }
}
