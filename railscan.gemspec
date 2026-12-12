# frozen_string_literal: true

require_relative "lib/railscan/version"

Gem::Specification.new do |spec|
  spec.name = "railscan"
  spec.version = Railscan::VERSION
  spec.authors = ["meganemura"]
  spec.summary = "Read a booted Rails app's models, write RBS that names every column and association, and report Steep's diagnostics in the model's words."
  spec.homepage = "https://github.com/meganemura/railscan"
  spec.license = "MIT"
  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "rubygems_mfa_required" => "true"
  }
  spec.required_ruby_version = ">= 3.3.0"
  spec.files = Dir["lib/**/*.rb", "sig/manifest.yaml", "sig/**/*.rbs", "exe/*", "README.md", "README.ja.md", "CHANGELOG.md", "LICENSE"]
  spec.bindir = "exe"
  spec.executables = ["railscan"]
  # `railscan check` reads Steep's type check service in process, and that
  # service is not a public API, so one minor version is allowed. rbs and
  # prism come with it.
  spec.add_dependency "steep", ">= 2.1.0", "< 2.2"
end
