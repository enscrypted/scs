using Unity.XR.CoreUtils;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace SCS.Editor.Build
{
    /// <summary>Handles to the Bootstrap scene being generated, passed to every contributor.</summary>
    public sealed class BootstrapSceneContext
    {
        public BootstrapSceneContext(Scene scene, XROrigin origin, Camera camera, GameObject scsRoot)
        {
            Scene = scene;
            Origin = origin;
            Camera = camera;
            ScsRoot = scsRoot;
        }

        /// <summary>The new, not yet saved scene.</summary>
        public Scene Scene { get; }

        /// <summary>The tracking origin. Move this, never the tracked camera.</summary>
        public XROrigin Origin { get; }

        /// <summary>The head-tracked main camera (driven by a TrackedPoseDriver; do not move it).</summary>
        public Camera Camera { get; }

        /// <summary>Parent for SCS runtime objects that are not part of the XR rig.</summary>
        public GameObject ScsRoot { get; }
    }
}
