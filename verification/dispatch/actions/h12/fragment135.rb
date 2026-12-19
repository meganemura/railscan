require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
html,xml,string,app = %w[html5 nokogiri string application_helper].map { |name| File.read("tmp/pre-frag135/#{name}.rbs") }
unless held.include?("standard_fragment")
  html.sub!(/(def self.fragment: .* -> )untyped$/) { $1+"::Nokogiri::HTML5::DocumentFragment" } or raise
  html << <<~RBS
    class ::Nokogiri::HTML5::DocumentFragment
      def search: (::String) -> ::Nokogiri::XML::NodeSet
      def children: () -> ::Nokogiri::XML::NodeSet
      def to_html: () -> ::String
    end
  RBS
end
unless held.include?("standard_node")
  xml.sub!("class Node\n",<<~RBS) or raise
    class Node
      def name: () -> ::String
      def `[]`: (::String) -> ::String?
      def children: () -> ::Nokogiri::XML::NodeSet
      def replace: (::Nokogiri::XML::NodeSet) -> ::Nokogiri::XML::NodeSet
      def text: () -> ::String
      def content=: (::String) -> ::String
  RBS
  xml.sub!("class NodeSet\n",<<~RBS) or raise
    class NodeSet
      def each: () { (::Nokogiri::XML::Node) -> untyped } -> self
      def find_index: () { (::Nokogiri::XML::Node) -> untyped } -> ::Integer?
      def count: () -> ::Integer
      def first: () -> ::Nokogiri::XML::Node?
      def last: () -> ::Nokogiri::XML::Node?
  RBS
end
unless held.include?("safe_buffer")
  string.sub!(/(def html_safe: .* -> )untyped$/) { $1+"::String" } or raise
  unless held.include?("standard_fragment")
    app.sub!(/(def excerpt_fragment_around_link: .* -> )untyped$/) { $1+"::String" } or raise
  end
end
%w[nokogiri/html5 nokogiri string application_helper].zip([html,xml,string,app]).each { |key,text| File.write("#{root}/sig/sigfactory/#{key}.rbs",text) }
File.write("#{root}/fragment135-proof.json",JSON.pretty_generate({held:,rules:%w[standard_fragment standard_node safe_buffer],source:Digest::SHA256.file("#{root}/app/helpers/application_helper.rb").hexdigest}))
