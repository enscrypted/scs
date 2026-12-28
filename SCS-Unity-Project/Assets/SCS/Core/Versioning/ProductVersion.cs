using System;
using System.Globalization;
using System.Text;

namespace SCS.Core.Versioning
{
    /// <summary>
    /// An immutable dotted version with an optional suffix, for the versions SCS records about itself and
    /// its environment: XREAL SDK <c>3.1.9</c>, Unity <c>6000.0.85f2</c>, Control Glasses
    /// <c>3.1.2.20260626155612</c>, a labelled release such as <c>3.1.9 Preview</c>.
    /// </summary>
    /// <remarks>
    /// <para>Format: one or more numeric components separated by dots, then an optional suffix. Components
    /// are ASCII digits only and are stored as <see cref="long"/>, because build stamps such as
    /// <c>20260626155612</c> do not fit in an <see cref="int"/>. Leading zeros are accepted and dropped
    /// (<c>1.01</c> parses as <c>1.1</c>), so <see cref="ToString"/> returns the canonical form.</para>
    /// <para>The suffix is everything after the last component. It may follow the number directly
    /// (<c>85f2</c>) or after one separator: a space, <c>-</c> or <c>+</c> (<c>3.1.9 Preview</c>,
    /// <c>3.1.9-rc1</c>). The separator is kept for formatting only; comparison and equality use the suffix
    /// text without it. A suffix contains no whitespace or control characters.</para>
    /// <para>Ordering: numeric components first, left to right, with missing components counting as zero
    /// (<c>3.1</c> equals <c>3.1.0</c>). Between equal numbers, a version without a suffix sorts after any
    /// version with one, as with pre-releases in semantic versioning (<c>3.1.9 Preview</c> &lt;
    /// <c>3.1.9</c>). Two suffixes compare as opaque text in natural order: runs of digits compare by
    /// numeric value and other runs compare ordinally (case-sensitive), so Unity's channel letters order
    /// <c>a1</c> &lt; <c>b1</c> &lt; <c>f1</c> &lt; <c>f2</c> &lt; <c>f10</c> &lt; <c>p1</c>. Equal digit values with different
    /// leading zeros still differ (<c>f1</c> &lt; <c>f01</c>), so two suffixes are equal only when their text is
    /// identical. Unity versions always carry a channel letter, so they are only compared with each other
    /// in practice.</para>
    /// <para><c>default(ProductVersion)</c> has no components and formats as an empty string; by the
    /// missing-components rule it equals <c>0</c>.</para>
    /// </remarks>
    public readonly struct ProductVersion : IEquatable<ProductVersion>, IComparable<ProductVersion>
    {
        readonly long[] _components;
        readonly string _suffix;
        readonly char _separator;

        ProductVersion(long[] components, string suffix, char separator)
        {
            _components = components;
            _suffix = suffix;
            _separator = separator;
        }

        /// <summary>Number of numeric components as parsed (<c>6000.0.85f2</c> has 3).</summary>
        public int ComponentCount => _components == null ? 0 : _components.Length;

        /// <summary>The numeric component at <paramref name="index"/>, counted from the left.</summary>
        /// <exception cref="ArgumentOutOfRangeException">Index is negative or not below <see cref="ComponentCount"/>.</exception>
        public long this[int index]
        {
            get
            {
                if (index < 0 || index >= ComponentCount)
                    throw new ArgumentOutOfRangeException(nameof(index), index, "No such version component.");
                return _components[index];
            }
        }

        /// <summary>The suffix without its separator (<c>f2</c>, <c>Preview</c>), or an empty string.</summary>
        public string Suffix => _suffix ?? string.Empty;

        /// <summary>True when the version has a suffix.</summary>
        public bool HasSuffix => !string.IsNullOrEmpty(_suffix);

        /// <summary>Parses <paramref name="text"/>; see the type remarks for the format.</summary>
        /// <exception cref="ArgumentNullException"><paramref name="text"/> is null.</exception>
        /// <exception cref="FormatException"><paramref name="text"/> is not a valid version.</exception>
        public static ProductVersion Parse(string text)
        {
            if (text == null)
                throw new ArgumentNullException(nameof(text));
            if (!TryParse(text, out var version))
                throw new FormatException($"Not a valid version: \"{text}\".");
            return version;
        }

        /// <summary>Parses <paramref name="text"/> without throwing; see the type remarks for the format.</summary>
        /// <returns>False for null, empty or malformed text, with <paramref name="version"/> set to default.</returns>
        public static bool TryParse(string text, out ProductVersion version)
        {
            version = default;
            if (string.IsNullOrEmpty(text))
                return false;

            var componentCount = 1;
            var numbersEnd = 0;
            while (numbersEnd < text.Length && (IsAsciiDigit(text[numbersEnd]) || text[numbersEnd] == '.'))
            {
                if (text[numbersEnd] == '.')
                    componentCount++;
                numbersEnd++;
            }

            var components = new long[componentCount];
            var start = 0;
            for (var i = 0; i < componentCount; i++)
            {
                var end = text.IndexOf('.', start, numbersEnd - start);
                if (end < 0)
                    end = numbersEnd;
                // An empty component means a leading, doubled or trailing dot, or no number at all.
                if (end == start)
                    return false;
                // NumberStyles.None allows digits only and fails on overflow.
                if (!long.TryParse(text.Substring(start, end - start), NumberStyles.None, CultureInfo.InvariantCulture, out components[i]))
                    return false;
                start = end + 1;
            }

            var separator = '\0';
            var suffixStart = numbersEnd;
            if (suffixStart < text.Length && IsSeparator(text[suffixStart]))
            {
                separator = text[suffixStart];
                suffixStart++;
                if (suffixStart == text.Length)
                    return false;
            }

            for (var i = suffixStart; i < text.Length; i++)
            {
                if (char.IsWhiteSpace(text[i]) || char.IsControl(text[i]))
                    return false;
            }

            var suffix = suffixStart < text.Length ? text.Substring(suffixStart) : null;
            version = new ProductVersion(components, suffix, separator);
            return true;
        }

        /// <summary>Orders by numeric components, then by suffix; see the type remarks.</summary>
        public int CompareTo(ProductVersion other)
        {
            var count = Math.Max(ComponentCount, other.ComponentCount);
            for (var i = 0; i < count; i++)
            {
                var order = ComponentOrZero(i).CompareTo(other.ComponentOrZero(i));
                if (order != 0)
                    return order;
            }

            if (HasSuffix != other.HasSuffix)
                return HasSuffix ? -1 : 1;
            return CompareSuffixes(Suffix, other.Suffix);
        }

        /// <summary>True when <see cref="CompareTo"/> returns zero: equal numbers (missing components are zero) and the same suffix.</summary>
        public bool Equals(ProductVersion other) => CompareTo(other) == 0;

        public override bool Equals(object obj) => obj is ProductVersion other && Equals(other);

        public override int GetHashCode()
        {
            // Trailing zero components are skipped so that 3.1 and 3.1.0 hash alike, as Equals requires.
            var significant = ComponentCount;
            while (significant > 0 && _components[significant - 1] == 0)
                significant--;

            var hash = new HashCode();
            for (var i = 0; i < significant; i++)
                hash.Add(_components[i]);
            hash.Add(Suffix, StringComparer.Ordinal);
            return hash.ToHashCode();
        }

        /// <summary>The canonical text: components without leading zeros, then the separator and suffix as parsed.</summary>
        public override string ToString()
        {
            var builder = new StringBuilder();
            for (var i = 0; i < ComponentCount; i++)
            {
                if (i > 0)
                    builder.Append('.');
                builder.Append(_components[i].ToString(CultureInfo.InvariantCulture));
            }

            if (HasSuffix)
            {
                if (_separator != '\0')
                    builder.Append(_separator);
                builder.Append(_suffix);
            }
            return builder.ToString();
        }

        public static bool operator ==(ProductVersion left, ProductVersion right) => left.Equals(right);
        public static bool operator !=(ProductVersion left, ProductVersion right) => !left.Equals(right);
        public static bool operator <(ProductVersion left, ProductVersion right) => left.CompareTo(right) < 0;
        public static bool operator >(ProductVersion left, ProductVersion right) => left.CompareTo(right) > 0;
        public static bool operator <=(ProductVersion left, ProductVersion right) => left.CompareTo(right) <= 0;
        public static bool operator >=(ProductVersion left, ProductVersion right) => left.CompareTo(right) >= 0;

        long ComponentOrZero(int index) => index < ComponentCount ? _components[index] : 0;

        static bool IsAsciiDigit(char c) => c >= '0' && c <= '9';

        static bool IsSeparator(char c) => c == ' ' || c == '-' || c == '+';

        /// <summary>Natural order: digit runs by numeric value (any length), other runs ordinally.</summary>
        static int CompareSuffixes(string a, string b)
        {
            var i = 0;
            var j = 0;
            while (i < a.Length && j < b.Length)
            {
                var aDigits = IsAsciiDigit(a[i]);
                var bDigits = IsAsciiDigit(b[j]);
                var aEnd = RunEnd(a, i, aDigits);
                var bEnd = RunEnd(b, j, bDigits);

                var order = aDigits && bDigits
                    ? CompareDigitRuns(a, i, aEnd, b, j, bEnd)
                    : CompareTextRuns(a, i, aEnd, b, j, bEnd);
                if (order != 0)
                    return order;

                i = aEnd;
                j = bEnd;
            }
            return (a.Length - i).CompareTo(b.Length - j);
        }

        static int RunEnd(string s, int start, bool digits)
        {
            var end = start;
            while (end < s.Length && IsAsciiDigit(s[end]) == digits)
                end++;
            return end;
        }

        static int CompareTextRuns(string a, int aStart, int aEnd, string b, int bStart, int bEnd)
        {
            var aLength = aEnd - aStart;
            var bLength = bEnd - bStart;
            var order = string.CompareOrdinal(a, aStart, b, bStart, Math.Min(aLength, bLength));
            return order != 0 ? Math.Sign(order) : aLength.CompareTo(bLength);
        }

        /// <summary>Compares two digit runs by value without parsing, so runs longer than a long still order correctly.</summary>
        static int CompareDigitRuns(string a, int aStart, int aEnd, string b, int bStart, int bEnd)
        {
            var aValueStart = aStart;
            var bValueStart = bStart;
            while (aValueStart < aEnd - 1 && a[aValueStart] == '0')
                aValueStart++;
            while (bValueStart < bEnd - 1 && b[bValueStart] == '0')
                bValueStart++;

            var valueLengthOrder = (aEnd - aValueStart).CompareTo(bEnd - bValueStart);
            if (valueLengthOrder != 0)
                return valueLengthOrder;
            var digitOrder = string.CompareOrdinal(a, aValueStart, b, bValueStart, aEnd - aValueStart);
            if (digitOrder != 0)
                return Math.Sign(digitOrder);
            // Same value: the run with fewer leading zeros sorts first, so "f1" and "f01" stay distinct and
            // CompareTo returns zero only for identical suffixes (which GetHashCode relies on).
            return (aEnd - aStart).CompareTo(bEnd - bStart);
        }
    }
}
