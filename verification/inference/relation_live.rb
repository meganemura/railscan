# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "relation_constructor"
require_relative "relation_transfer"

Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  FileUtils.remove_entry(File.join(root,"sig"))
  File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "Sigfactory.types_from_bodies = true" }
  source = File.read(File.join(__dir__,"relation_cases.rb"))
  source = ConstructorCase.add(source) if ENV["CONSTRUCT"]
  paths = %w[topic alert].map do |name|
    path = "app/models/#{name}.rb"
    host = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).find { _1.constant_path.slice == name.capitalize } or raise
    model = host.slice
    File.write(File.join(root,path),model+"\n")
    path
  end
  runner = source[/^ActiveRecord::Schema.verbose.*?^end$/m] + "\n" + <<~APP
    require #{File.join(__dir__,"relation_constructor.rb").inspect}
    probes = {"Topic.enabled.order(:id)"=>Topic.enabled.order(:id),"Topic.enabled.ordered"=>Topic.enabled.ordered}
    methods = #{paths.inspect}.flat_map do |path|
      file = File.expand_path(path)
      RelationExits.solve(File.read(file),[Topic,Alert],probes,file,constructor:RelationConstructor).to_a
    end.to_h
    puts JSON.generate(methods)
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  proofs = JSON.parse(output.lines.last)
  raise output unless proofs.size == (ENV["CONSTRUCT"] ? 4 : 3)
  puts JSON.generate(proofs:)
  if ENV["STORE"]
    desk = RelationTransfer::SOURCE
    desk = desk.sub("  private","  def external(value) = stash(value)\n  private") if ENV["EXTERNAL"]
    desk = desk.sub("  private","  def forward(arg) = external(arg)\n  private") if ENV["RELAY"]
    paths << "app/models/desk.rb"
    File.write(File.join(root,paths.last),desk)
  end
  status,out,err = Shop.sigfactory(root,"rbs")
  raise out+err unless status.zero?
  sigs = %w[topic alert].map { File.join(root,"sig/sigfactory/#{_1}.rbs") }
  pending = {}
  link = identity = nil
  [:base,:model,:client].each do |stage|
    projected = stage != :base
    declarations = []
    targets = {}
    text = sigs.map do |sig|
      body = File.read(sig)
      if projected
        body = body.gsub(/(def self\.(\w+): .* -> )(?:::Array\[untyped\]|untyped)$/) do |original|
          head,name = $1,$2
          proof = proofs[name]
          if proof
            head + "::Array[#{proof.fetch("normal")}]"
          elsif pending[name]
            head + pending.fetch(name)
          else
            original
          end
        end
        if ENV["SELF_RESULT"]
          proofs.each_value do |evidence|
            next unless evidence["tail"] == "self" && evidence["target"].downcase == File.basename(sig,".rbs")
            body = body.sub(/(def #{Regexp.escape(evidence.fetch("method"))}: .* -> )untyped$/) { $1 + "self" }
          end
        end
        File.write(sig,body)
      end
      name = File.basename(sig,".rbs").capitalize
      body.scan(/def self\.(\w+): .* -> (.*)$/).each { |key,type| targets["::#{name}.#{key}"] = type }
      declarations.concat(body.lines.grep(/visible\?|score|def prepare:/))
      body.lines.grep(/def self\.(ranked|insert_missing|issue|top|first_id|assemble|preview):/)
    end.flatten
    project = Shop.project(root)
    project.returning_nil(true)
    raise "missing nil coverage" unless project.without_nil(paths).empty?
    calls = project.calls(paths)
    bodies = project.results(paths).to_h { [_1.name,_1.body] }
    if stage == :client && desk
      desk_file = File.join(root,"sig/sigfactory/desk.rbs")
      refs = calls.select { _1.path == paths.last }
      link = RelationTransfer.analyze(desk,targets,refs)
      identity = RelationTransfer.analyze(desk,targets,refs,open:true)
      puts JSON.generate(identity:,before:File.read(desk_file),link:,refs:refs.map(&:to_h))
    end
    if stage == :model
      %w[top first_id preview].each do |name|
        candidate = bodies[name]
        pending[name] = candidate if candidate&.match?(/\A\((?:::\w+ \| nil|nil \| ::\w+)\)\z/)
      end
    end
    puts JSON.generate(declarations:,stage:,bodies:,projected:,text:,calls:calls.map { _1.to_h.slice(:path,:line,:name,:kind,:reached) },
      diagnostics:project.diagnostics(paths).map { |d,_| [d.line,d.message] }.sort,failed:project.failed.keys)
  end
  if desk
    file = File.join(root,"sig/sigfactory/desk.rbs")
    raw = File.read(file)
    (link ? [:union,:bound] : ENV["RELAY"] ? [:withdraw,:open,:relay] : [:withdraw,:open]).each do |kind|
      selected = [:open,:relay].include?(kind) ? identity : link
      candidate = RelationTransfer.emit(raw,selected,kind:)
      2.times do |iteration|
        File.write(file,candidate)
        project = Shop.project(root)
        project.returning_nil(true)
        raise unless project.without_nil(paths).empty?
        bodies = project.results([paths.last]).to_h { [_1.name,_1.body] }
        diagnostics = project.diagnostics(paths).map { |d,_| [d.line,d.message] }.sort
        calls = project.calls(paths).map { _1.to_h.slice(:path,:line,:name,:kind,:reached) }
        puts JSON.generate(kind:,iteration:,candidate:,bodies:,diagnostics:,calls:,failed:project.failed.keys)
        break if !selected || !diagnostics.empty? || !project.failed.empty?
        candidate = candidate.gsub(/(def (\w+): .* -> )untyped$/) do |original|
          name,head = $2,$1
          next original if [:open,:relay].include?(kind) && !selected[:edges].key?(name.to_sym)
          type = bodies[name]
          next original unless type&.match?(/\A\((?:::Topic|::Alert|::Integer|nil)(?: \| (?:nil|::Topic|::Alert|::Integer))+\)\z/) && type.include?("nil")
          head + type
        end
      end
    end
  end
end
