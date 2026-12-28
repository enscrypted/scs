namespace SCS.Editor.Build
{
    /// <summary>
    /// Adds objects to the generated Bootstrap scene. <see cref="BootstrapSceneBuilder"/> finds every
    /// non-abstract implementation with <c>TypeCache</c>, creates it with its public parameterless
    /// constructor, and calls <see cref="Contribute"/> after the XR rig and the <c>SCS</c> root exist.
    /// A block that needs a permanent component in the scene adds one contributor class in its own
    /// files; it never edits the builder or the saved scene (ROADMAP section 3, convention 7).
    /// </summary>
    public interface IBootstrapSceneContributor
    {
        /// <summary>Contributors run in ascending order; ties run in type-name, then assembly-name order.</summary>
        int Order { get; }

        /// <summary>Adds this contributor's objects. An exception fails the scene build.</summary>
        void Contribute(BootstrapSceneContext context);
    }
}
