require_relative "lib/spin_cord/version"

Gem::Specification.new do |spec|
  spec.name = "spin-cord"
  spec.version = SpinCord::VERSION
  spec.authors = ["SpinCord contributors"]
  spec.summary = "Discord bot requests and sign-in for CRuby and Spinel"
  spec.description = "Discord messages, polls, webhooks, slash commands, interaction verification and OAuth2 sign-in."
  spec.license = "MIT"
  spec.homepage = "https://github.com/rubyspins/spin-cord"
  spec.required_ruby_version = ">= 3.4"

  # Explicit file list works before the first git commit and ships both require spellings.
  spec.files = [
    "LICENSE",
    "CHANGELOG.md",
    "README.md",
    "spin.toml",
    "spin-cord.rb",
    "spin_cord.rb",
    *Dir.glob("lib/**/*.rb", base: __dir__).sort,
    *Dir.glob("sig/**/*.rbs", base: __dir__).sort
  ].uniq
  spec.require_paths = ["lib"]
  # rbs -I sig validate checks the signatures in sig/ (bin/verify runs it).
  spec.add_development_dependency "rbs", ">= 3.4", "< 5"
  spec.metadata = {
    "rubygems_mfa_required" => "true",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md"
  }
end
