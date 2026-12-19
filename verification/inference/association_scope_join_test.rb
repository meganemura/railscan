# frozen_string_literal: true
require_relative "association_scope_join"
src = <<~CODE
  module Visibility
    class_methods do
      def visible(user: Current.user)
        if user.present?
          combined
        else
          published
        end
      end
      def combined(actor: Current.user)
        actor.posts.or(published).distinct
      end
    end
  end
CODE
check = ->(s) { AssociationScopeJoin.shape(s,"Current.user") }
raise unless check.call(src)==%w[Visibility::ClassMethods visible combined user actor posts published]
["actor.posts.or(hidden).distinct","actor&.posts.or(published).distinct","actor.posts.or(published).first"].each do |tail|
  raise if check.call(src.sub("actor.posts.or(published).distinct",tail))
end
raise if check.call(src.sub("actor: Current.user","actor: nil"))
raise if check.call(src.sub("combined","combined(actor: user)"))
raise if check.call(src.sub("combined","return nil; combined"))
