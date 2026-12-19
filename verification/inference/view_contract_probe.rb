# frozen_string_literal: true
# Conditional research probe for one saved boot only. The output is a sparse
# overlay for a fresh copy, never a replacement of the original measurement.
require "json"
require "digest"
require "fileutils"
require "rbs"

module ViewContractProbe
  module_function
  BOOT = "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
  RAILS = "439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
  VIEWS = %w[Application Arrangement Books Invitations Leaves Translations Version].map { "::#{_1}Helper::_View" }
  TAG = "::ActionView::Helpers::TagHelper"
  NAV = "::ActionView::Helpers::NavigationHelper"
  ELEMENTS = %w[button dd dialog div dl dt label li nav ol span style].freeze

  def transfer(owner,src,custom:,forward:)
    if [TAG,*VIEWS].include?(owner)
      block = owner==TAG ? "untyped" : "?"
      expected = "def tag: (?untyped name, ?untyped options, ?untyped open, ?untyped escape) ?{ (#{block}) -> untyped } -> untyped"
      return unless src==expected
      "def tag: () -> #{TAG}::TagBuilder\n         | "+src.delete_prefix("def tag: ")
    elsif owner==TAG+"::TagBuilder"
      name = src[/\Adef (\w+): /,1]
      return unless ELEMENTS.include?(name) || (custom && %w[house_md house_md_toolbar].include?(name))
      return unless src=="def #{name}: (?untyped content, ?escape: untyped, **untyped options) ?{ (?) -> untyped } -> untyped"
      src.delete_suffix("untyped")+"::String"
    elsif owner==NAV
      name = src[/\Adef (button_to|link_to): /,1]
      return unless name && src=="def #{name}: (?untyped name, ?untyped options, ?untyped html_options) ?{ (untyped) -> untyped } -> untyped"
      base = src.delete_suffix("untyped")+"::String"
      return base unless name=="button_to" && forward
      "def button_to: (untyped url, **untyped options) ?{ (untyped) -> untyped } -> ::String\n                 | "+base.delete_prefix("def button_to: ")
    end
  end

  def build(full,out,custom:false,forward:true)
    boot = Digest::SHA256.file(File.join(full,"facts.json")).hexdigest
    raise "different boot: recheck premises" unless boot==BOOT
    raise if File.exist?(out) || File.exist?(out+".json")
    root = File.join(full,"sig/sigfactory")
    changes = {}
    files = {}
    Dir.glob("#{root}/**/*.rbs").sort.each do |p|
      src = File.read(p)
      next unless src.include?("def tag:") || src.include?("def button_to:") || src.include?(TAG+"::TagBuilder")
      rel = p.delete_prefix(root+"/")
      fresh = src.dup
      RBS::Parser.parse_signature(src).last.each do |decl|
        next unless decl.respond_to?(:members)
        owner = decl.name.to_s
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          old = m.location.source
          new_type = transfer(owner,old,custom:,forward:) or next
          key = owner+"#"+m.name.to_s
          raise key unless !changes.key?(key) && src.lines.count("  "+old+"\n")==1
          changes[key] = [rel,m.location.start_line,old,new_type]
          fresh.sub!("  "+old+"\n","  "+new_type+"\n")
        end
      end
      next if fresh==src
      RBS::Parser.parse_signature(fresh)
      files[rel]=fresh
    end
    raise "contract shape changed: #{changes.size}" unless changes.size==22+(custom ? 2 : 0)
    files.each do |rel,src|
      FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
      File.write(File.join(out,rel),src)
    end
    proof = {boot:,rails:RAILS,evidence:[],custom:,forward:,changes:,
      assumes:"Standard ActionView dispatch, no memo replacement or nonlocal block exits. Normal html_safe, content_tag, form_tag and prefix results are strings. Forwarding models one positional argument plus a keyword Hash with or without block. Custom requires no concrete override before method_missing. Revoke on API, lookup, control or input changes."}
    File.write(out+".json",JSON.pretty_generate(proof))
    p [changes.size,files.size]
  end
end
if $PROGRAM_NAME==__FILE__
  ViewContractProbe.build(*ARGV,custom:ENV["CUSTOM"]=="1",forward:ENV["POSITIONAL_ONLY"]!="1")
end
