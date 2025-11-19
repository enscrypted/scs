using UnityEngine;
// using NRKernal; // Placeholder for NRSDK

namespace SCS.Spatial
{
    public class AnchorSystem : MonoBehaviour
    {
        [SerializeField] private GameObject _subtitlePrefab;
        private OneEuroFilter _filterX;
        private OneEuroFilter _filterY;
        private OneEuroFilter _filterZ;

        void Start()
        {
            _filterX = new OneEuroFilter(minCutoff: 1.0f, beta: 0.007f);
            _filterY = new OneEuroFilter(minCutoff: 1.0f, beta: 0.007f);
            _filterZ = new OneEuroFilter(minCutoff: 1.0f, beta: 0.007f);
        }

        public void UpdateAnchor(Vector3 rawPosition)
        {
            // Apply 1Euro Filter
            float x = _filterX.Filter(rawPosition.x);
            float y = _filterY.Filter(rawPosition.y);
            float z = _filterZ.Filter(rawPosition.z);
            Vector3 filteredPos = new Vector3(x, y, z);

            // TODO: Map to NRSDK Depth Mesh
            // Raycast from Camera to filteredPos to find surface
            
            if (_subtitlePrefab != null)
            {
                _subtitlePrefab.transform.position = filteredPos;
                _subtitlePrefab.transform.LookAt(Camera.main.transform);
            }
        }
    }
}
