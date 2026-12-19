# frozen_string_literal: true
# Additional conditional derivations, after counting the Writer. Never
# overwrite a concrete slot, and retain the original path dependencies.
module FlowPaths
  def self.run(root)
    program = File.expand_path("verification/dispatch/derive/paths.rb")
    Bundler.with_unbundled_env do
      env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => "#{root}/Gemfile" }
      system(env,"bundle","exec","ruby","bin/rails","runner",program,chdir: root,exception: true)
    end
    JSON.parse(File.read("#{root}/paths.json")).filter_map do |row|
      next unless row["candidate"]
      deps = row.fetch("dependencies").grep(Hash)
      next if deps.empty?
      deps.each { |r| raise unless Digest::SHA256.file(File.join(root,r.fetch("file"))).hexdigest == r.fetch("sha") }
      {"target"=>row.fetch("owner").delete_prefix("::"), "selector"=>row.fetch("name"),
       "singleton"=>row.fetch("singleton"), "type"=>"(#{row.fetch('candidate')})",
       "file"=>deps.first.fetch("file"), "sha"=>deps.first.fetch("sha"), "path"=>row}
    end
  end
end
