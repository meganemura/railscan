# frozen_string_literal: true
require_relative "inventory"
module DataOwner
  module_function
  # Preserve the original slot IDs. Only rebind the key for matching a
  # declaration when the complete DefNode is directly inside Data.define.
  def bind(root,rows)
    path = "app/models/comment.rb"
    text = File.binread("#{root}/#{path}")
    hash = Digest::SHA256.hexdigest(text)
    raise unless hash == "6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
    ast = Prism.parse(text)
    raise unless ast.success?
    classes = ast.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == "Comment" }
    raise unless classes.one?
    assigns = classes.first.body.body.grep(Prism::ConstantWriteNode).select { _1.name == :Tokens }
    raise unless assigns.one?
    call = assigns.first.value
    raise unless Prism::CallNode === call && call.receiver.slice == "Data" && call.name == :define &&
      call.arguments.slice == ":comment, :tokens" && Prism::BlockNode === call.block
    methods = call.block.body.body
    raise unless methods.map(&:slice) == ["def terms = tokens.uniq.sort","def count = tokens.size"]
    bound = methods.map do |m|
      site = [m.location.start_line,m.location.start_offset,m.location.end_offset]
      found = rows.select { _1[:path] == path && _1[:sha] == hash && _1[:site] == site }
      raise unless found.one? && !m.receiver
      r = found.first
      old = r[:key]
      raise unless old.map(&:to_s) == ["::Comment","instance",m.name.to_s]
      r[:key] = ["::Comment::Tokens",*old.drop(1)]
      raise unless rows.count { _1[:key] == r[:key] } == 1
      r[:data_owner] = {source:path,sha:hash,site:site,original:old,owner:r[:key],
        factory:call.location.start_offset}
    end
    bound
  end
end
