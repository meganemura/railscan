# frozen_string_literal: true
require_relative "inventory"
require "tmpdir"

module RequestCompare
  extend self
  M = RBS::AST::Members

  def scan(dir)
    files = {}
    index = Hash.new { |h,k| h[k] = [] }
    Dir.glob("**/*.rbs",base:dir).sort.each do |path|
      src = File.read(File.join(dir,path))
      files[path] = Digest::SHA256.hexdigest(src)
      RBS::Parser.parse_signature(src).last.each do |decl|
        next unless decl.respond_to?(:members)
        visibility = :public
        decl.members.each do |m|
          case m
          when M::Private then visibility = :private
          when M::Public then visibility = :public
          when M::MethodDefinition, M::Alias, M::AttrReader, M::AttrAccessor
            name = M::Alias === m ? m.new_name : m.name
            kinds = m.kind == :singleton_instance ? [:singleton,:instance] : [m.kind]
            kinds.each do |kind|
              key = ["::" + decl.name.to_s.delete_prefix("::"),kind.to_s,name.to_s]
              index[key] << [m,{file:path,line:m.location.start_line,
                visibility:(m.respond_to?(:visibility) && m.visibility || visibility),
                signature:m.location.source}]
            end
          when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
            raise "nested declaration unsupported in #{path}"
          end
        end
      end
    end
    raise "no RBS files" if files.empty?
    [files,index]
  end

  def classify(matches,expected)
    return :missing_explicit if matches.empty?
    return :ambiguous unless matches.one?
    m = matches.first.first
    return :unsupported unless M::MethodDefinition === m && m.kind == :instance
    return :overload if m.overloading? || !m.overloads.one?
    t = m.overloads.first.method_type
    return :shape unless t.type.is_a?(RBS::Types::Function) &&
      t.type.param_to_s.empty? && t.type_params.empty? && !t.block&.required
    r = t.type.return_type
    return :untyped_result if RBS::Types::Bases::Any === r
    return :void if RBS::Types::Bases::Void === r
    r.to_s == expected ? :same_result : :different_spelling_or_type
  end

  def compare(actual,dir,visibility={})
    files,index = scan(dir)
    rows = actual.filter_map do |id,expected|
      next unless expected
      key = JSON.parse(id).first
      matches = index[key]
      {id:id,expected:expected,status:classify(matches,expected),
        expected_visibility:visibility.fetch(key,:private),
        visibility_change:matches.any? { _1.last[:visibility] != visibility.fetch(key,:private) },
        matches:matches.map(&:last)}
    end
    {files:files,total:actual.size,counts:rows.map { _1[:status] }.tally,rows:rows}
  end
end

if $PROGRAM_NAME == __FILE__
  root,fresh,product,output = ARGV
  raise "ROOT FRESH PRODUCT OUTPUT" unless ARGV.size == 4
  Dir.mktmpdir do |dir|
    replay = "#{dir}/replay"
    system(RbConfig.ruby,"#{__dir__}/request_bundle.rb",root,replay,exception:true)
    hashes = %w[certificate.json lookup/arm0.rbs param/plans.json].to_h do |path|
      digest = Digest::SHA256.file("#{replay}/#{path}").hexdigest
      raise "stale #{path}" unless digest == Digest::SHA256.file("#{fresh}/#{path}").hexdigest
      [path,digest]
    end
    actual = JSON.parse(File.read("#{replay}/certificate.json")).first.fetch("actual")
    visibility = JSON.parse(File.read("#{replay}/lookup/lookup.json")).to_h do |q|
      [q.fetch("key"),q["visibility"] == "" ? :public : :private]
    end
    report = RequestCompare.compare(actual,product,visibility)
    File.open(output,"wx") { _1.puts JSON.pretty_generate(report.merge(inputs:hashes,rbs:RBS::VERSION)) }
    p report[:counts]
  end
end
