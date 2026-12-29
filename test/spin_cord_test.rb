require_relative "../spin_cord"

def check(actual, expected)
  raise "Expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

# RFC 8032 section 7.1, test 2 (one-byte message 0x72).
key = "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"
signature = "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da" \
            "085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"
check(SpinCord::Interaction.signed?(key, signature, "r", ""), true)
check(SpinCord::Interaction.signed?(key, signature, "s", ""), false)
check(SpinCord::Interaction.signed?(key, signature, "r", "\xff".b), false)
check(SpinCord::Interaction.signed?(key, "00#{signature[2..]}", "r", ""), false)
check(SpinCord::Interaction.signed?("00#{key[2..]}", signature, "r", ""), false)
check(SpinCord::Interaction.signed?(key[2..], signature, "r", ""), false)
check(SpinCord::Interaction.signed?(key, signature[2..], "r", ""), false)
check(SpinCord::Interaction.signed?(key, signature, "", ""), false)
check(SpinCord::Interaction.signed?(nil, signature, "r", ""), false)

verifier = SpinCord::Interaction::Verifier.new(key)
check(verifier.signed?(signature, "r", ""), true)
check(verifier.signed?(signature, "r", "changed"), false)
check(SpinCord.pieces(""), [])
check(SpinCord.pieces("a" * 2000).map(&:size), [2000])
check(SpinCord.pieces("a" * 2001).map(&:size), [2000, 1])
check(SpinCord.pieces("a" * 4001).map(&:size), [2000, 2000, 1])
check(SpinCord.pieces("a" * 1999 + "😀b"), ["a" * 1999, "😀b"])
check(SpinCord.pieces("a" * 1996 + "👩🏽‍💻b"), ["a" * 1996, "👩🏽‍💻b"])
check(SpinCord.pieces("aaaaaaa\nbb cc", 10), ["aaaaaaa", "bb cc"])
check(SpinCord.pieces("aa\nbbbbbb ccccc", 10), %W[aa\nbbbbbb ccccc])

puts "Interaction and text checks passed"
