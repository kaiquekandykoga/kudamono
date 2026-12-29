# frozen_string_literal: true

require_relative "lib/kudamono/version"

Gem::Specification.new do |spec|
  spec.name = "kudamono"
  spec.version = Kudamono::VERSION
  spec.authors = ["Kaíque Kandy Koga"]
  spec.email = ["kaiquekandykoga@gmail.com"]
  spec.summary = "A compact, dependency-free TUI framework exposed as a Ruby DSL."
  spec.description = "Build terminal apps by declaring state, key bindings, timers and a view."
  spec.license = "BSD-3-Clause"
  spec.homepage = "https://github.com/kaiquekandykoga/kudamono"
  spec.required_ruby_version = ">= 3.2"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/master/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "examples/**/*.rb", "doc/*.md", "README.md", "CHANGELOG.md", "LICENSE.txt"]
  end
  spec.require_paths = ["lib"]
end
