using System.Collections;
using NUnit.Framework;
using SCS.Runtime.Diagnostics;
using UnityEngine;
using UnityEngine.TestTools;

namespace SCS.Tests.PlayMode
{
    /// <summary>Proves the player loop runs in PlayMode tests and the runtime assemblies load. No XR: that is verified on device.</summary>
    public class RuntimeSmokeTests
    {
        [UnityTest]
        public IEnumerator RuntimeInfo_AfterOneFrame_ReportsVersionsAndPlatform()
        {
            var startFrame = Time.frameCount;

            yield return null;

            Assert.That(Time.frameCount, Is.GreaterThan(startFrame), "the player loop advanced a frame");
            Assert.That(RuntimeInfo.AppVersion.ComponentCount, Is.Positive, $"app version \"{Application.version}\" parses");
            Assert.That(RuntimeInfo.UnityVersion.ToString(), Is.EqualTo(Application.unityVersion));
            Assert.That(RuntimeInfo.UnityVersion.HasSuffix, Is.True, "Unity versions carry a channel letter");
            Assert.That(RuntimeInfo.Platform, Is.Not.Empty);
        }
    }
}
