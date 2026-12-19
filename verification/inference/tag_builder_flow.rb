require_relative "tag_flow"

module TagBuilderFlow
  module_function
  BUILDER = "::ActionView::Helpers::TagHelper::TagBuilder"
  BASE = "::ActionView::Helpers::TagHelper"
  OLD = "  def tag: (?untyped name, ?untyped options, ?untyped open, ?untyped escape) ?{ (untyped) -> untyped } -> untyped"

  def specialize(text,owners)
    active = nil
    text.lines.map do |line|
      active = $1 if line =~ /^(?:class|module|interface) (\S+)/
      active = nil if line=="end\n"
      if owners.include?(active) && [OLD,OLD.sub("(untyped)","(?)")].include?(line.chomp)
        "  def tag: () -> #{BUILDER}\n         | #{line.chomp.delete_prefix("  def tag: ")}\n"
      else
        line
      end
    end.join
  end
end

if $PROGRAM_NAME==__FILE__
  dir,ledger,api_path,pairs,out = ARGV
  d = JSON.parse(File.read(ledger))
  sha = Digest::SHA256.file(api_path).hexdigest
  raise unless sha=="55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb"
  api = File.read(api_path)
  sites = JSON.parse(File.read(pairs)).flat_map do |file|
    file["pairs"].filter_map do |pos,a,b|
      next unless pos.last=="tag" && a["method_decls"]&.one? && a["method_decls"]==b["method_decls"] &&
        a["kind"]=="typed" && b["kind"]=="typed" && a["arguments"].to_a.empty?
      decl = a["method_decls"].first
      next unless decl.end_with?("::_View#tag") || decl==TagBuilderFlow::BASE+"#tag"
      raise unless d["sources"][file["path"]]==file["sha"]
      [file["path"],pos,decl.delete_suffix("#tag")]
    end
  end
  owners = sites.map(&:last).uniq
  raise if owners.empty? || File.exist?(out)
  elements = []
  edits = {}
  Dir.glob("#{dir}/**/*.rbs").each do |file|
    src = File.read(file)
    fresh = TagBuilderFlow.specialize(src,owners)
    if src.lines.include?("class #{TagBuilderFlow::BUILDER}\n")
      fresh = fresh.lines.map do |line|
        name = line[/^  def (\w+): .* -> untyped$/,1]
        if name && api.match?(/^ +define_element :#{name}, code_generator: code_generator$/)
          elements << name
          line.sub(/ -> untyped$/, " -> ::String")
        else
          line
        end
      end.join
    end
    next if fresh==src
    RBS::Parser.parse_signature(fresh)
    rel = file.delete_prefix(dir+"/")
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),fresh)
    edits[rel] = [src,fresh].map { Digest::SHA256.hexdigest(_1) }
  end
  d["tag_builder"] = {sha:,sites:,elements:,edits:,assumes:"standard tag lookup, initialized or absent memo, no replacement, standard html_safe, normal block completion. Revoke on API, receiver, memo writer or control flow changes. Keep original fallback."}
  p [sites.size,owners.size,elements,edits.size]
  File.write(out+".json",JSON.generate(d))
end
