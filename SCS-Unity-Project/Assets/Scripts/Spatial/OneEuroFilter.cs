using UnityEngine;

namespace SCS.Spatial
{
    public class OneEuroFilter
    {
        // Parameters
        private float _minCutoff;
        private float _beta;
        private float _dCutoff;

        // State
        private float _prevValue;
        private float _dxPrev;
        private float _tPrev;

        public OneEuroFilter(float minCutoff = 1.0f, float beta = 0.0f, float dCutoff = 1.0f)
        {
            _minCutoff = minCutoff;
            _beta = beta;
            _dCutoff = dCutoff;
            _prevValue = 0f;
            _dxPrev = 0f;
            _tPrev = -1f;
        }

        public float Filter(float value, float timestamp = -1f)
        {
            if (timestamp < 0) timestamp = Time.time;

            if (_tPrev < 0)
            {
                _prevValue = value;
                _tPrev = timestamp;
                return value;
            }

            float dt = timestamp - _tPrev;
            float dx = (value - _prevValue) / dt;
            float edx = LowPassFilter(dx, _dxPrev, dt, _dCutoff);
            
            float cutoff = _minCutoff + _beta * Mathf.Abs(edx);
            float result = LowPassFilter(value, _prevValue, dt, cutoff);

            _prevValue = result;
            _dxPrev = edx;
            _tPrev = timestamp;

            return result;
        }

        private float LowPassFilter(float x, float prevX, float dt, float cutoff)
        {
            float te = 1.0f / (2.0f * Mathf.PI * cutoff);
            float alpha = 1.0f / (1.0f + te / dt);
            return prevX + alpha * (x - prevX);
        }
    }
}
