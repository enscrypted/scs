using System;
using NUnit.Framework;
using SCS.Core.Versioning;

namespace SCS.Tests.EditMode.Versioning
{
    public class ProductVersionTests
    {
        [TestCase("3.1.9", new long[] { 3, 1, 9 }, "")]
        [TestCase("6000.0.85f2", new long[] { 6000, 0, 85 }, "f2")]
        [TestCase("3.1.2.20260626155612", new long[] { 3, 1, 2, 20260626155612 }, "")]
        [TestCase("1.0", new long[] { 1, 0 }, "")]
        [TestCase("7", new long[] { 7 }, "")]
        [TestCase("3.1.9 Preview", new long[] { 3, 1, 9 }, "Preview")]
        [TestCase("3.1.9-rc1", new long[] { 3, 1, 9 }, "rc1")]
        [TestCase("3.1.9+build.5", new long[] { 3, 1, 9 }, "build.5")]
        [TestCase("1.01", new long[] { 1, 1 }, "")]
        [TestCase("1.2 3", new long[] { 1, 2 }, "3", Description = "after a separator, a suffix may start with a digit")]
        public void Parse_ValidText_ReadsComponentsAndSuffix(string text, long[] components, string suffix)
        {
            var version = ProductVersion.Parse(text);

            Assert.That(version.ComponentCount, Is.EqualTo(components.Length));
            for (var i = 0; i < components.Length; i++)
                Assert.That(version[i], Is.EqualTo(components[i]), $"component {i}");
            Assert.That(version.Suffix, Is.EqualTo(suffix));
            Assert.That(version.HasSuffix, Is.EqualTo(suffix.Length > 0));
        }

        [TestCase(null)]
        [TestCase("")]
        [TestCase(" ")]
        [TestCase("f2", Description = "no number")]
        [TestCase(".1", Description = "leading dot")]
        [TestCase("1.", Description = "trailing dot")]
        [TestCase("1..2", Description = "empty component")]
        [TestCase("1.2.x", Description = "suffix after a dot")]
        [TestCase("-1", Description = "sign")]
        [TestCase("+1", Description = "sign")]
        [TestCase(" 1.2", Description = "leading whitespace")]
        [TestCase("1.2 ", Description = "separator without suffix")]
        [TestCase("1.2-", Description = "separator without suffix")]
        [TestCase("1.2 Pre view", Description = "whitespace inside the suffix")]
        [TestCase("1.2\tx", Description = "tab is not a separator")]
        [TestCase("1.2  x", Description = "two separators")]
        [TestCase("99999999999999999999", Description = "component overflows a long")]
        [TestCase("١.٢", Description = "non-ASCII (Arabic-Indic) digits")]
        public void TryParse_InvalidText_ReturnsFalseAndDefault(string text)
        {
            var parsed = ProductVersion.TryParse(text, out var version);

            Assert.That(parsed, Is.False);
            Assert.That(version.ComponentCount, Is.Zero);
        }

        [Test]
        public void Parse_InvalidText_ThrowsFormatException()
        {
            Assert.That(() => ProductVersion.Parse("1..2"), Throws.TypeOf<FormatException>());
        }

        [Test]
        public void Parse_Null_ThrowsArgumentNullException()
        {
            Assert.That(() => ProductVersion.Parse(null), Throws.TypeOf<ArgumentNullException>());
        }

        [TestCase("3.1.0", "3.1.9")]
        [TestCase("3.1.9", "3.2")]
        [TestCase("3.9", "3.10", Description = "components compare as numbers, not text")]
        [TestCase("3.1", "3.1.1", Description = "missing components count as zero")]
        [TestCase("3.1.2.20260101000000", "3.1.2.20260626155612", Description = "build stamps beyond int range")]
        [TestCase("3.1.9 Preview", "3.1.9", Description = "a suffix sorts before the plain release")]
        [TestCase("6000.0.85a1", "6000.0.85b1", Description = "Unity alpha before beta")]
        [TestCase("6000.0.85b1", "6000.0.85f1", Description = "Unity beta before final")]
        [TestCase("6000.0.85f1", "6000.0.85f2")]
        [TestCase("6000.0.85f2", "6000.0.85f10", Description = "digits inside a suffix compare as numbers")]
        [TestCase("6000.0.85f2", "6000.0.85p1", Description = "Unity final before patch")]
        [TestCase("6000.0.85p1", "6000.0.86a1", Description = "numbers decide before the suffix")]
        [TestCase("1.0f1", "1.0f01", Description = "equal digit values with fewer leading zeros first")]
        [TestCase("3.1.9-alpha", "3.1.9-beta", Description = "text-only suffixes compare ordinally")]
        [TestCase("1.0f99999999999999999999", "1.0f100000000000000000000", Description = "suffix digit runs longer than a long")]
        public void CompareTo_LowerVersion_SortsBeforeHigher(string lower, string higher)
        {
            var low = ProductVersion.Parse(lower);
            var high = ProductVersion.Parse(higher);

            Assert.That(low.CompareTo(high), Is.Negative);
            Assert.That(high.CompareTo(low), Is.Positive);
            Assert.That(low < high, Is.True);
            Assert.That(high > low, Is.True);
            Assert.That(low <= high && high >= low, Is.True);
            Assert.That(low == high, Is.False);
        }

        [TestCase("3.1.9", "3.1.9")]
        [TestCase("3.1", "3.1.0", Description = "missing components count as zero")]
        [TestCase("3.1.0.0", "3.1", Description = "several trailing zeros")]
        [TestCase("1.01", "1.1", Description = "leading zeros are dropped")]
        [TestCase("3.1.9 Preview", "3.1.9-Preview", Description = "the separator is formatting only")]
        public void Equals_SameVersion_IsEqualWithSameHashCode(string a, string b)
        {
            var first = ProductVersion.Parse(a);
            var second = ProductVersion.Parse(b);

            Assert.That(first.Equals(second), Is.True);
            Assert.That(first.Equals((object)second), Is.True);
            Assert.That(first == second, Is.True);
            Assert.That(first != second, Is.False);
            Assert.That(first.CompareTo(second), Is.Zero);
            Assert.That(first.GetHashCode(), Is.EqualTo(second.GetHashCode()));
        }

        [TestCase("3.1.9", "3.1.9 Preview")]
        [TestCase("6000.0.85f1", "6000.0.85F1", Description = "suffixes are case-sensitive")]
        [TestCase("1.0f1", "1.0f01", Description = "suffix text must be identical")]
        public void Equals_DifferentVersion_IsNotEqual(string a, string b)
        {
            var first = ProductVersion.Parse(a);
            var second = ProductVersion.Parse(b);

            Assert.That(first.Equals(second), Is.False);
            Assert.That(first != second, Is.True);
        }

        [Test]
        public void Equals_OtherType_IsFalse()
        {
            Assert.That(ProductVersion.Parse("3.1.9").Equals("3.1.9"), Is.False);
        }

        [TestCase("3.1.9")]
        [TestCase("6000.0.85f2")]
        [TestCase("3.1.2.20260626155612")]
        [TestCase("3.1.9 Preview")]
        [TestCase("3.1.9-rc1")]
        [TestCase("3.1.9+build.5")]
        [TestCase("0")]
        public void ToString_CanonicalText_RoundTrips(string text)
        {
            Assert.That(ProductVersion.Parse(text).ToString(), Is.EqualTo(text));
        }

        [TestCase("1.01", "1.1")]
        [TestCase("007.0f2", "7.0f2")]
        public void ToString_LeadingZeros_FormatsCanonically(string text, string expected)
        {
            Assert.That(ProductVersion.Parse(text).ToString(), Is.EqualTo(expected));
        }

        [Test]
        public void Default_HasNoComponents_FormatsEmptyAndEqualsZero()
        {
            var empty = default(ProductVersion);

            Assert.That(empty.ComponentCount, Is.Zero);
            Assert.That(empty.HasSuffix, Is.False);
            Assert.That(empty.Suffix, Is.Empty);
            Assert.That(empty.ToString(), Is.Empty);
            Assert.That(empty, Is.EqualTo(ProductVersion.Parse("0")));
            Assert.That(empty.GetHashCode(), Is.EqualTo(ProductVersion.Parse("0").GetHashCode()));
        }

        [TestCase(-1)]
        [TestCase(3)]
        public void Indexer_OutOfRange_Throws(int index)
        {
            var version = ProductVersion.Parse("3.1.9");

            Assert.That(() => version[index], Throws.TypeOf<ArgumentOutOfRangeException>());
        }
    }
}
