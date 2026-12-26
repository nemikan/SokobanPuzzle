namespace System.IO;

// A 128-bit hash of a node's key bytes (two rounds of a 64-bit mix with different seeds).
static class Hashing128
{
    public static (ulong, ulong) Of(byte[] k, int n)
    {
        ulong a = 0x9E3779B97F4A7C15UL ^ (ulong)n, b = 0xC2B2AE3D27D4EB4FUL + (ulong)n;
        int i = 0;
        while (i < n)
        {
            ulong v = 0; int sh = 0;
            while (sh < 64 && i < n) { v |= (ulong)k[i++] << sh; sh += 8; }
            a = Mix(a ^ v); b = Mix(b + v * 0x165667B19E3779F9UL + 1);
        }
        return (a, b);
    }
    static ulong Mix(ulong x) { x ^= x >> 30; x *= 0xBF58476D1CE4E5B9UL; x ^= x >> 27; x *= 0x94D049BB133111EBUL; return x ^ (x >> 31); }
}
