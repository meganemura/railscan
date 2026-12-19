import Audit
namespace Audit.Rows
-- Results.last: SIGFACTORY_LAST_STATEMENT=1 and prior expressions cannot alter selected exit type
def r1 (f : Facts) : Prop := Premise f .exit
-- Results.tail: typed terminal expression and all normal paths
def r2 (f : Facts) : Prop := Premise f .exit
-- Overloads: every runtime shape represented, all reachable results agree
def r3 (f : Facts) : Prop := Premise f .entry
-- Scarp.value: no chosen_by_untyped or untyped_branch
def r4 (f : Facts) : Prop := Premise f .exit
-- Steep.value: no untyped branch, builder loss or differing overload
def r5 (f : Facts) : Prop := Premise f .exit
-- contract.guard: guard reader remains stable after check
def r6 (f : Facts) : Prop := Premise f .state
-- Results.union: all branches including nil and exceptional exits
def r7 (f : Facts) : Prop := Premise f .exit
-- ATTRIBUTE.%s: column loaded, nullability and cast stable across writes
def r8 (f : Facts) : Prop := Premise f .state
-- Guards.halts: all actual dispatches perform or raise
def r9 (f : Facts) : Prop := Premise f .state
-- Reassigned: every reachable assignment checked, initialization dominates
def r10 (f : Facts) : Prop := Premise f .state
-- Assigned: write dominates every read including callbacks
def r11 (f : Facts) : Prop := Premise f .state
-- Foreign.ivars: external evidence matches revision and owner
def r12 (f : Facts) : Prop := Premise f .state
-- Guarded: guarded read unchanged on all incoming paths
def r13 (f : Facts) : Prop := Premise f .state
-- ChangedReads: aliasing and mutation invalidate stale guards
def r14 (f : Facts) : Prop := Premise f .state
-- Replaced: intermediate nil cannot escape before replacement
def r15 (f : Facts) : Prop := Premise f .state
-- Results.ivar: every reaching write represented incl inherited and external
def r16 (f : Facts) : Prop := Premise f .state
-- Contract.48.activerecord/migrations: ActiveRecord::Schema::<<self#[]: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Schema.[]@0,ActiveSupport::Concern#append_features@0
def r17 (f : Facts) : Prop := Premise f .dispatch
-- attribute.writer: accepted values and column conversion
def r18 (f : Facts) : Prop := Premise f .state
-- Contract.27.actionpack/strong_parameters: ActionController::StrongParameters#params: reviewed bodies + receiver chain + runtime configuration: ActionController::StrongParameters#params@0
def r19 (f : Facts) : Prop := Premise f .dispatch
-- Contract.8.actionpack/controller_results: ActionController::Instrumentation#redirect_to: reviewed bodies + receiver chain + runtime configuration: ActionController::Instrumentation#redirect_to@0,ActionController::Flash#redirect_to@0,ActionController::Redirecting#redirect_to@0,ActionController::Redirecting#_extract_redirect_to_status@0
def r20 (f : Facts) : Prop := Premise f .dispatch
-- Results.return: all nonlocal returns cross the intended boundary
def r21 (f : Facts) : Prop := Premise f .exit
-- Unsaved: track until save, failed save retains nullability
def r22 (f : Facts) : Prop := Premise f .state
-- route: helper defined and returns string
def r23 (f : Facts) : Prop := Premise f .dispatch
-- route.mounted: engine helper owner and mounting stable
def r24 (f : Facts) : Prop := Premise f .dispatch
-- Contract.29.actionview/partial_renders: renders ActionView::Helpers::RenderingHelper#render through 7549748c68cebefd129c51e342d11db3365d8708e42eafbb500b9810cb8836e3: reviewed bodies + receiver chain + runtime configuration: ActionView::Helpers::RenderingHelper#render@0,ActionView::Base#initialize@0,ActionView::Base#assign@0,ActionView::Base#in_rendering_context@0,ActionView::Renderer#render@0,ActionView::Renderer#render_to_object@0,ActionView::Renderer#render_partial@0,ActionView::Renderer#render_partial_to_object@0,ActionView::PartialRenderer#render@0,ActionView::PartialRenderer#render_partial_template@0,ActionView::PartialRenderer#find_template@0,ActionView::ObjectRenderer#render_object_with_partial@0,ActionView::ObjectRenderer#render_partial_template@0,ActionView::CollectionRenderer#render_collection_with_partial@0,ActionView::CollectionRenderer#render_collection@0,ActionView::CollectionRenderer#collection_with_template@0,ActionView::CollectionCaching#cache_collection_render@0,ActionView::Rendering#render_to_body@0,ActionView::Rendering#_render_template@0,ActionView::Rendering#view_context@0,ActionView::ViewPaths#lookup_context@0,ActionView::ViewPaths#_prefixes@0,ActionView::ViewPaths::ClassMethods#_prefixes@0,ActionView::ViewPaths::ClassMethods#local_prefixes@0,AbstractController::Rendering#render@0,AbstractController::Rendering#view_assigns@0,ActionController::Rendering#render@0,ActionController::Rendering#render_to_body@0,ActionController::Renderers#render_to_body@0,ActionController::Instrumentation#render@0,ActionController::Streaming#_render_template@0
def r25 (f : Facts) : Prop := Premise f .dispatch
-- Contract.30.actionview/partial_renders: renders ActionView::Helpers::RenderingHelper#render through 9329515e61c96e88c8cb23761bd5744a4aa58f7f37379d00be6fc7d70ada5323: reviewed bodies + receiver chain + runtime configuration: ActionView::Helpers::RenderingHelper#render@0,ActionView::Base#initialize@0,ActionView::Base#assign@0,ActionView::Base#in_rendering_context@0,ActionView::Renderer#render@0,ActionView::Renderer#render_to_object@0,ActionView::Renderer#render_partial@0,ActionView::Renderer#render_partial_to_object@0,ActionView::PartialRenderer#render@0,ActionView::PartialRenderer#render_partial_template@0,ActionView::PartialRenderer#find_template@0,ActionView::ObjectRenderer#render_object_with_partial@0,ActionView::ObjectRenderer#render_partial_template@0,ActionView::CollectionRenderer#render_collection_with_partial@0,ActionView::CollectionRenderer#render_collection@0,ActionView::CollectionRenderer#collection_with_template@0,ActionView::CollectionCaching#cache_collection_render@0,ActionView::Rendering#render_to_body@0,ActionView::Rendering#_render_template@0,ActionView::Rendering#view_context@0,ActionView::ViewPaths#lookup_context@0,ActionView::ViewPaths#_prefixes@0,ActionView::ViewPaths::ClassMethods#_prefixes@0,ActionView::ViewPaths::ClassMethods#local_prefixes@0,AbstractController::Rendering#render@0,AbstractController::Rendering#view_assigns@0,ActionController::Rendering#render@0,ActionController::Rendering#render_to_body@0,ActionController::Renderers#render_to_body@0,ActionController::Instrumentation#render@0,ActionController::Streaming#_render_template@0,ActionView::CollectionRenderer#collection_into_buffer@0
def r26 (f : Facts) : Prop := Premise f .dispatch
-- Contract.6.actionpack/controller_renders: ActionController::Instrumentation#render: reviewed bodies + receiver chain + runtime configuration: ActionController::Instrumentation#render@0,ActionController::Rendering#render@0,AbstractController::Rendering#render@0,ActionController::Rendering#render_to_body@0,ActionController::Renderers#render_to_body@0,ActionView::Rendering#render_to_body@0,ActionView::Rendering#_render_template@0,ActionController::Streaming#_render_template@0
def r27 (f : Facts) : Prop := Premise f .dispatch
-- ViewVariables: every render transfers assigned variable with same type
def r28 (f : Facts) : Prop := Premise f .state
-- template.locals: locals supplied on every template entry
def r29 (f : Facts) : Prop := Premise f .entry
-- SINGULAR.%s: generated target, nil and rollback paths, actual dispatch
def r30 (f : Facts) : Prop := Premise f .dispatch
-- Registry.new: failed save and unsaved reads admitted
def r31 (f : Facts) : Prop := Premise f .dispatch
-- record.constructors: struct and data fields and initializer agree
def r32 (f : Facts) : Prop := Premise f .entry
-- Results.index: assignment returns RHS, not send result
def r33 (f : Facts) : Prop := Premise f .exit
-- ATTRIBUTE.%s=: column loaded, nullability and cast stable across writes
def r34 (f : Facts) : Prop := Premise f .state
-- Registry.where: receiver, argument form, adapter and overload match
def r35 (f : Facts) : Prop := Premise f .dispatch
-- Contract.10.actionpack/flash_and_session: ActionController::Base#flash: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActionDispatch::Flash::RequestMethods#flash@0
def r36 (f : Facts) : Prop := Premise f .dispatch
-- Contract.12.actionpack/flash_and_session: ActionDispatch::TestProcess#flash: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::TestProcess#flash@0,ActionDispatch::Flash::RequestMethods#flash@0
def r37 (f : Facts) : Prop := Premise f .dispatch
-- Contract.14.actionpack/flash_and_session: ActionView::Helpers::ControllerHelper#flash: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActionDispatch::Flash::RequestMethods#flash@0
def r38 (f : Facts) : Prop := Premise f .dispatch
-- Contract.17.actionpack/integration_readers: answers ActionDispatch::Integration::Runner#flash: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#method_missing@0,ActionDispatch::Integration::Runner#respond_to_missing?@0,ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0
def r39 (f : Facts) : Prop := Premise f .dispatch
-- Contract.101.activesupport/blank_literals: TrueClass#present?: reviewed bodies + receiver chain + runtime configuration: TrueClass#present?@0
def r40 (f : Facts) : Prop := Premise f .dispatch
-- Contract.97.activesupport/blank_literals: FalseClass#present?: reviewed bodies + receiver chain + runtime configuration: FalseClass#present?@0
def r41 (f : Facts) : Prop := Premise f .dispatch
-- Contract.99.activesupport/blank_literals: NilClass#present?: reviewed bodies + receiver chain + runtime configuration: NilClass#present?@0
def r42 (f : Facts) : Prop := Premise f .dispatch
-- Assigned.halts: implicit raise and fail cannot return normally
def r43 (f : Facts) : Prop := Premise f .state
-- COLLECTION.%s: generated target, nil and rollback paths, actual dispatch
def r44 (f : Facts) : Prop := Premise f .dispatch
-- Contract.75.activerecord/record_persistence: %{model}#save!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Suppressor#save!@0,ActiveRecord::Transactions#save!@0,ActiveRecord::Validations#save!@0,ActiveRecord::Persistence#save!@0,ActiveRecord::Callbacks#create_or_update@0,ActiveRecord::Persistence#create_or_update@0
def r45 (f : Facts) : Prop := Premise f .dispatch
-- ATTRIBUTE.%s?: column loaded, nullability and cast stable across writes
def r46 (f : Facts) : Prop := Premise f .state
-- Contract.32.activemodel/model_errors: ActiveModel::Validations#errors: reviewed bodies + receiver chain + runtime configuration: ActiveModel::Validations#errors@0,ActiveModel::Validations#initialize_dup@0,ActiveModel::Validations#init_internals@0
def r47 (f : Facts) : Prop := Premise f .dispatch
-- Contract.51.activerecord/record_finders: %{model}::<<self#first: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r48 (f : Facts) : Prop := Premise f .dispatch
-- Contract.57.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#first: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0,ActiveRecord::Associations::CollectionProxy#find_nth_with_limit@0
def r49 (f : Facts) : Prop := Premise f .dispatch
-- Contract.63.activerecord/record_finders: %{model}::ActiveRecord_Relation#first: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r50 (f : Facts) : Prop := Premise f .dispatch
-- Registry.first: block and arity distinguish scalar, collection and relation
def r51 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_by: receiver, argument form, adapter and overload match
def r52 (f : Facts) : Prop := Premise f .dispatch
-- Contract.100.activesupport/blank_literals: TrueClass#blank?: reviewed bodies + receiver chain + runtime configuration: TrueClass#blank?@0
def r53 (f : Facts) : Prop := Premise f .dispatch
-- Contract.96.activesupport/blank_literals: FalseClass#blank?: reviewed bodies + receiver chain + runtime configuration: FalseClass#blank?@0
def r54 (f : Facts) : Prop := Premise f .dispatch
-- Contract.98.activesupport/blank_literals: NilClass#blank?: reviewed bodies + receiver chain + runtime configuration: NilClass#blank?@0
def r55 (f : Facts) : Prop := Premise f .dispatch
-- Overloads.nilBlock: nil block pass does not supply a block
def r56 (f : Facts) : Prop := Premise f .entry
-- FormatArms: SIGFACTORY_RESPOND_TO=1 and each selected format arm returns known type
def r57 (f : Facts) : Prop := Premise f .exit
-- Contract.31.activemodel/error_add: ActiveModel::Errors#add: reviewed bodies + receiver chain + runtime configuration: ActiveModel::Errors#add@0
def r58 (f : Facts) : Prop := Premise f .dispatch
-- Contract.138.railties/application_surface: Rails::<<self#application: reviewed bodies + receiver chain + runtime configuration: Rails::<<self#application@0
def r59 (f : Facts) : Prop := Premise f .dispatch
-- Contract.92.activerecord/relation_iteration: %{model}::ActiveRecord_Associations_CollectionProxy#each: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Associations::CollectionProxy#records@0,ActiveRecord::Associations::CollectionProxy#load_target@0,ActiveRecord::Associations::CollectionAssociation#load_target@0
def r60 (f : Facts) : Prop := Premise f .dispatch
-- Contract.93.activerecord/relation_iteration: %{model}::ActiveRecord_Relation#each: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Relation#records@0,ActiveRecord::Relation#load@0,ActiveRecord::Relation#exec_queries@0,ActiveRecord::Relation#instantiate_records@0
def r61 (f : Facts) : Prop := Premise f .dispatch
-- Registry.order: receiver, argument form, adapter and overload match
def r62 (f : Facts) : Prop := Premise f .dispatch
-- Contract.7.actionpack/controller_results: ActionController::Head#head: reviewed bodies + receiver chain + runtime configuration: ActionController::Head#head@0
def r63 (f : Facts) : Prop := Premise f .dispatch
-- Contract.19.actionpack/integration_readers: answers ActionDispatch::Integration::Runner#request: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#method_missing@0,ActionDispatch::Integration::Runner#respond_to_missing?@0,ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0
def r64 (f : Facts) : Prop := Premise f .dispatch
-- Contract.22.actionpack/request_and_response: ActionController::Metal#request: reviewed bodies + receiver chain + runtime configuration: ActionController::Metal#initialize@0,ActionController::Metal#set_request!@0,ActionController::Metal#dispatch@0
def r65 (f : Facts) : Prop := Premise f .dispatch
-- Registry.create!: receiver, argument form, adapter and overload match
def r66 (f : Facts) : Prop := Premise f .dispatch
-- Contract.74.activerecord/record_persistence: %{model}#save: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Suppressor#save@0,ActiveRecord::Transactions#save@0,ActiveRecord::Validations#save@0,ActiveRecord::Persistence#save@0,ActiveRecord::Callbacks#create_or_update@0,ActiveRecord::Persistence#create_or_update@0
def r67 (f : Facts) : Prop := Premise f .dispatch
-- SINGULAR.%s=: generated target, nil and rollback paths, actual dispatch
def r68 (f : Facts) : Prop := Premise f .dispatch
-- Contract.11.actionpack/flash_and_session: ActionController::Metal#session: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,Rack::Request::Helpers#session@0,ActionDispatch::Request#default_session@0
def r69 (f : Facts) : Prop := Premise f .dispatch
-- Contract.13.actionpack/flash_and_session: ActionDispatch::TestProcess#session: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::TestProcess#session@0,Rack::Request::Helpers#session@0,ActionDispatch::Request#default_session@0
def r70 (f : Facts) : Prop := Premise f .dispatch
-- Contract.15.actionpack/flash_and_session: ActionView::Helpers::ControllerHelper#session: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,Rack::Request::Helpers#session@0,ActionDispatch::Request#default_session@0
def r71 (f : Facts) : Prop := Premise f .dispatch
-- Contract.21.actionpack/integration_readers: answers ActionDispatch::Integration::Runner#session: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#method_missing@0,ActionDispatch::Integration::Runner#respond_to_missing?@0,ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0
def r72 (f : Facts) : Prop := Premise f .dispatch
-- query.associations: known associations, no displaced query
def r73 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_by!: receiver, argument form, adapter and overload match
def r74 (f : Facts) : Prop := Premise f .dispatch
-- Registry.any?: receiver, argument form, adapter and overload match
def r75 (f : Facts) : Prop := Premise f .dispatch
-- Registry.select: block and arity distinguish scalar, collection and relation
def r76 (f : Facts) : Prop := Premise f .dispatch
-- query.columns: projection shape and casts preserved
def r77 (f : Facts) : Prop := Premise f .state
-- column.tags: same-name columns agree across receiver union
def r78 (f : Facts) : Prop := Premise f .dispatch
-- proxy.<<: proxy target and transaction outcome including abort
def r79 (f : Facts) : Prop := Premise f .dispatch
-- Registry.pluck: receiver, argument form, adapter and overload match
def r80 (f : Facts) : Prop := Premise f .dispatch
-- query.batch: enumerator and block paths distinguished
def r81 (f : Facts) : Prop := Premise f .dispatch
-- Contract.118.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_called_back: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0
def r82 (f : Facts) : Prop := Premise f .dispatch
-- Contract.119.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_called_back_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0
def r83 (f : Facts) : Prop := Premise f .dispatch
-- Contract.120.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_saved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0
def r84 (f : Facts) : Prop := Premise f .dispatch
-- Contract.121.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_saved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0
def r85 (f : Facts) : Prop := Premise f .dispatch
-- Contract.122.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_unsaved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0
def r86 (f : Facts) : Prop := Premise f .dispatch
-- Contract.123.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy} for factory_unsaved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#with_traits@0
def r87 (f : Facts) : Prop := Premise f .dispatch
-- Registry.count: no hidden grouping, projection and cast match
def r88 (f : Facts) : Prop := Premise f .dispatch
-- Registry.empty?: receiver, argument form, adapter and overload match
def r89 (f : Facts) : Prop := Premise f .dispatch
-- query.registry: method answered by reviewed owner
def r90 (f : Facts) : Prop := Premise f .dispatch
-- Contract.94.activerecord/transaction: ActiveRecord::Transactions#transaction: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Transactions#transaction@0,ActiveRecord::Transactions::ClassMethods#transaction@0,ActiveRecord::ConnectionAdapters::DatabaseStatements#transaction@0,ActiveRecord::ConnectionAdapters::TransactionManager#within_new_transaction@0
def r91 (f : Facts) : Prop := Premise f .dispatch
-- Contract.95.activerecord/transaction: ActiveRecord::Transactions::ClassMethods#transaction: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Transactions::ClassMethods#transaction@0,ActiveRecord::ConnectionAdapters::DatabaseStatements#transaction@0,ActiveRecord::ConnectionAdapters::TransactionManager#within_new_transaction@0
def r92 (f : Facts) : Prop := Premise f .dispatch
-- Contract.82.activerecord/relation_batches: %{model}::<<self#find_each: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::Batches#find_each@0,ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r93 (f : Facts) : Prop := Premise f .dispatch
-- Contract.85.activerecord/relation_batches: %{model}::ActiveRecord_Associations_CollectionProxy#find_each: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#find_each@0,ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r94 (f : Facts) : Prop := Premise f .dispatch
-- Contract.88.activerecord/relation_batches: %{model}::ActiveRecord_Relation#find_each: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#find_each@0,ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r95 (f : Facts) : Prop := Premise f .dispatch
-- Registry.exists?: receiver, argument form, adapter and overload match
def r96 (f : Facts) : Prop := Premise f .dispatch
-- Contract.78.activerecord/record_persistence: %{model}#update: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#update@0,ActiveModel::AttributeAssignment#assign_attributes@0,ActiveRecord::Transactions#with_transaction_returning_status@0,ActiveRecord::Suppressor#save@0,ActiveRecord::Transactions#save@0,ActiveRecord::Validations#save@0,ActiveRecord::Persistence#save@0,ActiveRecord::Callbacks#create_or_update@0,ActiveRecord::Persistence#create_or_update@0
def r97 (f : Facts) : Prop := Premise f .dispatch
-- Registry.length: receiver, argument form, adapter and overload match
def r98 (f : Facts) : Prop := Premise f .dispatch
-- Registry.update: callback, abort and joined rollback exits included
def r99 (f : Facts) : Prop := Premise f .dispatch
-- Contract.79.activerecord/record_persistence: %{model}#update!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#update!@0,ActiveModel::AttributeAssignment#assign_attributes@0,ActiveRecord::Transactions#with_transaction_returning_status@0,ActiveRecord::Suppressor#save!@0,ActiveRecord::Transactions#save!@0,ActiveRecord::Validations#save!@0,ActiveRecord::Persistence#save!@0,ActiveRecord::Callbacks#create_or_update@0,ActiveRecord::Persistence#create_or_update@0
def r100 (f : Facts) : Prop := Premise f .dispatch
-- Registry.create: failed save and unsaved reads admitted
def r101 (f : Facts) : Prop := Premise f .dispatch
-- Registry.includes: receiver, argument form, adapter and overload match
def r102 (f : Facts) : Prop := Premise f .dispatch
-- Registry.joins: receiver, argument form, adapter and overload match
def r103 (f : Facts) : Prop := Premise f .dispatch
-- Registry.to_a: receiver, argument form, adapter and overload match
def r104 (f : Facts) : Prop := Premise f .dispatch
-- Registry.update!: callback, abort and joined rollback exits included
def r105 (f : Facts) : Prop := Premise f .dispatch
-- Contract.53.activerecord/record_finders: %{model}::<<self#last: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r106 (f : Facts) : Prop := Premise f .dispatch
-- Contract.59.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#last: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Associations::CollectionProxy#last@0,ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0,ActiveRecord::Associations::CollectionProxy#find_nth_with_limit@0
def r107 (f : Facts) : Prop := Premise f .dispatch
-- Contract.65.activerecord/record_finders: %{model}::ActiveRecord_Relation#last: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r108 (f : Facts) : Prop := Premise f .dispatch
-- Contract.80.activerecord/record_persistence: %{model}#update_column: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#update_column@0,ActiveRecord::Persistence#update_columns@0
def r109 (f : Facts) : Prop := Premise f .dispatch
-- Parameters.private: all private and initialize callers seen
def r110 (f : Facts) : Prop := Premise f .entry
-- Parameters.public: closed world and exact call targets
def r111 (f : Facts) : Prop := Premise f .entry
-- Registry.last: block and arity distinguish scalar, collection and relation
def r112 (f : Facts) : Prop := Premise f .dispatch
-- Registry.update_column: receiver, argument form, adapter and overload match
def r113 (f : Facts) : Prop := Premise f .dispatch
-- proxy.delete: proxy target and transaction outcome including abort
def r114 (f : Facts) : Prop := Premise f .dispatch
-- proxy.push: proxy target and transaction outcome including abort
def r115 (f : Facts) : Prop := Premise f .dispatch
-- ATTRIBUTE.%s_previously_changed?: column loaded, nullability and cast stable across writes
def r116 (f : Facts) : Prop := Premise f .state
-- Contract.105.devise/devise: Devise::Controllers::Helpers#current_%{scope}: reviewed bodies + receiver chain + runtime configuration: Devise::Controllers::Helpers.define_helpers@0,Devise.add_mapping@0,Warden::Proxy#authenticate@0
def r117 (f : Facts) : Prop := Premise f .dispatch
-- Contract.52.activerecord/record_finders: %{model}::<<self#first!: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#first!@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r118 (f : Facts) : Prop := Premise f .dispatch
-- Contract.58.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#first!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#first!@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0,ActiveRecord::Associations::CollectionProxy#find_nth_with_limit@0
def r119 (f : Facts) : Prop := Premise f .dispatch
-- Contract.64.activerecord/record_finders: %{model}::ActiveRecord_Relation#first!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#first!@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r120 (f : Facts) : Prop := Premise f .dispatch
-- Contract.9.actionpack/controller_results: ActionController::Redirecting#redirect_back_or_to: reviewed bodies + receiver chain + runtime configuration: ActionController::Redirecting#redirect_back_or_to@0,ActionController::Instrumentation#redirect_to@0,ActionController::Flash#redirect_to@0,ActionController::Redirecting#redirect_to@0,ActionController::Redirecting#_extract_redirect_to_status@0
def r121 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_or_initialize_by: failed save and unsaved reads admitted
def r122 (f : Facts) : Prop := Premise f .dispatch
-- Registry.first!: receiver, argument form, adapter and overload match
def r123 (f : Facts) : Prop := Premise f .dispatch
-- Registry.not: receiver, argument form, adapter and overload match
def r124 (f : Facts) : Prop := Premise f .dispatch
-- Registry.preload: receiver, argument form, adapter and overload match
def r125 (f : Facts) : Prop := Premise f .dispatch
-- Registry.size: no hidden grouping, projection and cast match
def r126 (f : Facts) : Prop := Premise f .dispatch
-- query.forward: relation delegates to target without result adaptation
def r127 (f : Facts) : Prop := Premise f .dispatch
-- scope: named scope returns relation, not arbitrary truthy value
def r128 (f : Facts) : Prop := Premise f .dispatch
-- scope.extension: extension applies to this scope
def r129 (f : Facts) : Prop := Premise f .dispatch
-- Contract.20.actionpack/integration_readers: answers ActionDispatch::Integration::Runner#response: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#method_missing@0,ActionDispatch::Integration::Runner#respond_to_missing?@0,ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0
def r130 (f : Facts) : Prop := Premise f .dispatch
-- Contract.23.actionpack/request_and_response: ActionController::Metal#response: reviewed bodies + receiver chain + runtime configuration: ActionController::Metal#initialize@0,ActionController::Metal#set_response!@0,ActionController::Metal#response=@0,ActionController::Metal#dispatch@0
def r131 (f : Facts) : Prop := Premise f .dispatch
-- Contract.69.activerecord/record_persistence: %{model}#assign_attributes: reviewed bodies + receiver chain + runtime configuration: ActiveModel::AttributeAssignment#assign_attributes@0
def r132 (f : Facts) : Prop := Premise f .dispatch
-- Registry.assign_attributes: receiver, argument form, adapter and overload match
def r133 (f : Facts) : Prop := Premise f .dispatch
-- Registry.build: failed save and unsaved reads admitted
def r134 (f : Facts) : Prop := Premise f .dispatch
-- proxy.reload: proxy target and transaction outcome including abort
def r135 (f : Facts) : Prop := Premise f .dispatch
-- Contract.5.actionmailer/mailer_mail: ActionMailer::Base#message: reviewed bodies + receiver chain + runtime configuration: ActionMailer::Base#initialize@0,ActionMailer::Base#process@0,Mail.new@0
def r136 (f : Facts) : Prop := Premise f .dispatch
-- CurrentAttributes: no unknown writes, reset and isolation covered
def r137 (f : Facts) : Prop := Premise f .state
-- Registry.find: block and arity distinguish scalar, collection and relation
def r138 (f : Facts) : Prop := Premise f .dispatch
-- Registry.none: receiver, argument form, adapter and overload match
def r139 (f : Facts) : Prop := Premise f .dispatch
-- Registry.or: receiver, argument form, adapter and overload match
def r140 (f : Facts) : Prop := Premise f .dispatch
-- proxy.destroy: proxy target and transaction outcome including abort
def r141 (f : Facts) : Prop := Premise f .dispatch
-- query.permitted: permitted keys and parameter semantics
def r142 (f : Facts) : Prop := Premise f .entry
-- ATTRIBUTE.saved_change_to_%s?: column loaded, nullability and cast stable across writes
def r143 (f : Facts) : Prop := Premise f .state
-- BELONGS_TO.%s_previously_changed?: generated target, nil and rollback paths, actual dispatch
def r144 (f : Facts) : Prop := Premise f .dispatch
-- Contract.81.activerecord/record_persistence: %{model}#update_columns: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#update_columns@0
def r145 (f : Facts) : Prop := Premise f .dispatch
-- Contract.84.activerecord/relation_batches: %{model}::<<self#in_batches: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r146 (f : Facts) : Prop := Premise f .dispatch
-- Contract.87.activerecord/relation_batches: %{model}::ActiveRecord_Associations_CollectionProxy#in_batches: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r147 (f : Facts) : Prop := Premise f .dispatch
-- Contract.90.activerecord/relation_batches: %{model}::ActiveRecord_Relation#in_batches: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r148 (f : Facts) : Prop := Premise f .dispatch
-- Registry.group: receiver, argument form, adapter and overload match
def r149 (f : Facts) : Prop := Premise f .dispatch
-- Registry.minimum: no hidden grouping, projection and cast match
def r150 (f : Facts) : Prop := Premise f .dispatch
-- Registry.none?: receiver, argument form, adapter and overload match
def r151 (f : Facts) : Prop := Premise f .dispatch
-- Registry.update_columns: receiver, argument form, adapter and overload match
def r152 (f : Facts) : Prop := Premise f .dispatch
-- Results.forward: same target arguments and normal result
def r153 (f : Facts) : Prop := Premise f .dispatch
-- Results.override: no missing declared inherited target
def r154 (f : Facts) : Prop := Premise f .dispatch
-- ATTRIBUTE.%s_changed?: column loaded, nullability and cast stable across writes
def r155 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_previously_was: column loaded, nullability and cast stable across writes
def r156 (f : Facts) : Prop := Premise f .state
-- COLLECTION.%s=: generated target, nil and rollback paths, actual dispatch
def r157 (f : Facts) : Prop := Premise f .dispatch
-- Contract.107.factory_bot/definitions: FactoryBot::DefinitionProxy#after: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,FactoryBot::Definition#after@0,FactoryBot::Definition#callback@0,FactoryBot::Callback#run@0,FactoryBot::Callback#syntax_runner@0
def r158 (f : Facts) : Prop := Premise f .dispatch
-- Contract.108.factory_bot/definitions: FactoryBot::DefinitionProxy#before: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,FactoryBot::Definition#before@0,FactoryBot::Definition#callback@0,FactoryBot::Callback#run@0,FactoryBot::Callback#syntax_runner@0
def r159 (f : Facts) : Prop := Premise f .dispatch
-- Contract.139.railties/application_surface: Rails::<<self#configuration: reviewed bodies + receiver chain + runtime configuration: Rails::<<self#configuration@0,Rails::<<self#application@0,Rails::Application#config@0
def r160 (f : Facts) : Prop := Premise f .dispatch
-- Contract.83.activerecord/relation_batches: %{model}::<<self#find_in_batches: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r161 (f : Facts) : Prop := Premise f .dispatch
-- Contract.86.activerecord/relation_batches: %{model}::ActiveRecord_Associations_CollectionProxy#find_in_batches: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r162 (f : Facts) : Prop := Premise f .dispatch
-- Contract.89.activerecord/relation_batches: %{model}::ActiveRecord_Relation#find_in_batches: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Batches#find_in_batches@0,ActiveRecord::Batches#in_batches@0,ActiveRecord::Batches#batch_on_loaded_relation@0,ActiveRecord::Batches#batch_on_unloaded_relation@0
def r163 (f : Facts) : Prop := Premise f .dispatch
-- Overloads.emptyKw: unknown keyword splat admits empty and nonempty
def r164 (f : Facts) : Prop := Premise f .entry
-- Parameters.initialize: constructor paths including subclasses closed
def r165 (f : Facts) : Prop := Premise f .entry
-- Receivers: lineage complete and stable
def r166 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_or_create_by: failed save and unsaved reads admitted
def r167 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_or_create_by!: receiver, argument form, adapter and overload match
def r168 (f : Facts) : Prop := Premise f .dispatch
-- Registry.left_outer_joins: receiver, argument form, adapter and overload match
def r169 (f : Facts) : Prop := Premise f .dispatch
-- Registry.maximum: no hidden grouping, projection and cast match
def r170 (f : Facts) : Prop := Premise f .dispatch
-- Registry.one?: receiver, argument form, adapter and overload match
def r171 (f : Facts) : Prop := Premise f .dispatch
-- Registry.pick: receiver, argument form, adapter and overload match
def r172 (f : Facts) : Prop := Premise f .dispatch
-- class_methods.intersection: declared base and mixin actually present
def r173 (f : Facts) : Prop := Premise f .dispatch
-- included.hook: all extension hosts represented
def r174 (f : Facts) : Prop := Premise f .dispatch
-- mailer: mailer action exposed and delivery wrapper preserved
def r175 (f : Facts) : Prop := Premise f .dispatch
-- ATTRIBUTE.%s_before_last_save: column loaded, nullability and cast stable across writes
def r176 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_before_type_cast: column loaded, nullability and cast stable across writes
def r177 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_change: column loaded, nullability and cast stable across writes
def r178 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_change_to_be_saved: column loaded, nullability and cast stable across writes
def r179 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_for_database: column loaded, nullability and cast stable across writes
def r180 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_in_database: column loaded, nullability and cast stable across writes
def r181 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_previous_change: column loaded, nullability and cast stable across writes
def r182 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_was: column loaded, nullability and cast stable across writes
def r183 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.%s_will_change!: column loaded, nullability and cast stable across writes
def r184 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.clear_%s_change: column loaded, nullability and cast stable across writes
def r185 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.restore_%s!: column loaded, nullability and cast stable across writes
def r186 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.saved_change_to_%s: column loaded, nullability and cast stable across writes
def r187 (f : Facts) : Prop := Premise f .state
-- ATTRIBUTE.will_save_change_to_%s?: column loaded, nullability and cast stable across writes
def r188 (f : Facts) : Prop := Premise f .state
-- Assigned.concern: every implementation reaches same initialization
def r189 (f : Facts) : Prop := Premise f .dispatch
-- BELONGS_TO.%s_changed?: generated target, nil and rollback paths, actual dispatch
def r190 (f : Facts) : Prop := Premise f .dispatch
-- Contract.1.actionmailbox/mailbox_mail: ActionMailbox::Base#inbound_email: reviewed bodies + receiver chain + runtime configuration: ActionMailbox::Base#initialize@0
def r191 (f : Facts) : Prop := Premise f .dispatch
-- Contract.102.activesupport/current_attributes: forwards ActiveSupport::CurrentAttributes::<<self#method_added: reviewed bodies + receiver chain + runtime configuration: ActiveSupport::CurrentAttributes::<<self#method_added@0,ActiveSupport::CurrentAttributes::<<self#instance@0,ActiveSupport::CurrentAttributes::<<self#method_missing@0,ActiveSupport::Delegation::<<self#generate@0
def r192 (f : Facts) : Prop := Premise f .dispatch
-- Contract.103.activesupport/delegations: forwards Module#delegate: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0
def r193 (f : Facts) : Prop := Premise f .dispatch
-- Contract.104.devise/devise: Devise::Controllers::Helpers#%{scope}_signed_in?: reviewed bodies + receiver chain + runtime configuration: Devise::Controllers::Helpers.define_helpers@0
def r194 (f : Facts) : Prop := Premise f .dispatch
-- Contract.106.devise/devise: guard Devise::Controllers::Helpers#authenticate_%{scope}!: reviewed bodies + receiver chain + runtime configuration: Devise::Controllers::Helpers.define_helpers@0,Devise::Controllers::Helpers#devise_controller?@0,Devise::Controllers::Helpers#warden@0,Warden::Proxy#authenticate!@0,Warden::Proxy#authenticate@0,Warden::Proxy#_perform_authentication@0,Warden::Proxy#user@0,AbstractController::Base#performed?@0,ActionController::Metal#performed?@0,ActionController::Metal#response_body=@0,AbstractController::Rendering#render@0,ActionController::Rendering#render_to_body@0,ActionController::Redirecting#redirect_to@0,ActionController::Head#head@0,ActionController process_action terminator
def r195 (f : Facts) : Prop := Premise f .dispatch
-- Contract.109.factory_bot/definitions: FactoryBot::DefinitionProxy#callback: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,FactoryBot::Definition#callback@0,FactoryBot::Callback#run@0,FactoryBot::Callback#syntax_runner@0
def r196 (f : Facts) : Prop := Premise f .dispatch
-- Contract.110.factory_bot/definitions: FactoryBot::DefinitionProxy#factory: reviewed bodies + receiver chain + runtime configuration: FactoryBot::DefinitionProxy#factory@0,FactoryBot::Syntax::Default::DSL#factory@0
def r197 (f : Facts) : Prop := Premise f .dispatch
-- Contract.111.factory_bot/definitions: FactoryBot::DefinitionProxy#initialize_with: reviewed bodies + receiver chain + runtime configuration: FactoryBot::DefinitionProxy#initialize_with@0,FactoryBot::Definition#define_constructor@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#method_tracking_evaluator@0
def r198 (f : Facts) : Prop := Premise f .dispatch
-- Contract.112.factory_bot/definitions: FactoryBot::DefinitionProxy#trait: reviewed bodies + receiver chain + runtime configuration: FactoryBot::DefinitionProxy#trait@0,FactoryBot::Trait#initialize@0
def r199 (f : Facts) : Prop := Premise f .dispatch
-- Contract.113.factory_bot/definitions: FactoryBot::DefinitionProxy#transient: reviewed bodies + receiver chain + runtime configuration: FactoryBot::DefinitionProxy#transient@0
def r200 (f : Facts) : Prop := Premise f .dispatch
-- Contract.114.factory_bot/definitions: FactoryBot::Syntax::Default#define: reviewed bodies + receiver chain + runtime configuration: FactoryBot::Syntax::Default#define@0,FactoryBot::Syntax::Default::DSL.run@0
def r201 (f : Facts) : Prop := Premise f .dispatch
-- Contract.115.factory_bot/definitions: FactoryBot::Syntax::Default::DSL#factory: reviewed bodies + receiver chain + runtime configuration: FactoryBot::Syntax::Default::DSL#factory@0
def r202 (f : Facts) : Prop := Premise f .dispatch
-- Contract.116.factory_bot/definitions: FactoryBot::Syntax::Default::DSL#trait: reviewed bodies + receiver chain + runtime configuration: FactoryBot::Syntax::Default::DSL#trait@0,FactoryBot::Trait#initialize@0
def r203 (f : Facts) : Prop := Premise f .dispatch
-- Contract.117.factory_bot/definitions: answers FactoryBot::DefinitionProxy#%{accessor}: reviewed bodies + receiver chain + runtime configuration: FactoryBot::DefinitionProxy#method_missing@0,FactoryBot::DefinitionProxy#__declare_attribute__@0,FactoryBot::DefinitionProxy#__valid_association_options?@0,FactoryBot::DefinitionProxy#add_attribute@0,FactoryBot::DefinitionProxy#association@0,FactoryBot::Attribute::Dynamic#to_proc@0,FactoryBot::Evaluator.define_attribute@0,FactoryBot::EvaluatorClassDefiner#initialize@0,FactoryBot::EvaluatorClassDefiner#evaluator_class@0
def r204 (f : Facts) : Prop := Premise f .dispatch
-- Contract.124.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_called_back: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r205 (f : Facts) : Prop := Premise f .dispatch
-- Contract.125.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_called_back_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r206 (f : Facts) : Prop := Premise f .dispatch
-- Contract.126.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_saved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r207 (f : Facts) : Prop := Premise f .dispatch
-- Contract.127.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_saved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r208 (f : Facts) : Prop := Premise f .dispatch
-- Contract.128.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_unsaved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r209 (f : Facts) : Prop := Premise f .dispatch
-- Contract.129.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_list for factory_unsaved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_list_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r210 (f : Facts) : Prop := Premise f .dispatch
-- Contract.130.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_called_back: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r211 (f : Facts) : Prop := Premise f .dispatch
-- Contract.131.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_called_back_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r212 (f : Facts) : Prop := Premise f .dispatch
-- Contract.132.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_saved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r213 (f : Facts) : Prop := Premise f .dispatch
-- Contract.133.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_saved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#compiled_to_create@0,FactoryBot::Evaluation#create@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r214 (f : Facts) : Prop := Premise f .dispatch
-- Contract.134.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_unsaved: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r215 (f : Facts) : Prop := Premise f .dispatch
-- Contract.135.factory_bot/strategies: FactoryBot::Syntax::Methods#%{strategy}_pair for factory_unsaved_traited: reviewed bodies + receiver chain + runtime configuration: FactoryBot::StrategySyntaxMethodRegistrar#define_pair_strategy_method@0,FactoryBot::StrategySyntaxMethodRegistrar#define_syntax_method@0,FactoryBot::FactoryRunner#initialize@0,FactoryBot::FactoryRunner#run@0,FactoryBot::Factory#run@0,FactoryBot::Factory#compiled_constructor@0,FactoryBot::Strategy.lookup_strategy@0,FactoryBot::AttributeAssigner#object@0,FactoryBot::AttributeAssigner#build_class_instance@0,FactoryBot::AttributeAssigner#decorated_evaluator@0,FactoryBot::Decorator#method_missing@0,FactoryBot::Decorator::NewConstructor#initialize@0,FactoryBot::Configuration#initialize@0,FactoryBot::Strategy::Build#result@0,FactoryBot::Strategy::Create#result@0,FactoryBot::Strategy::Stub#result@0,ActiveRecord::Inheritance::ClassMethods#new@0,ActiveRecord::Inheritance::ClassMethods#find_sti_class@0,FactoryBot::Factory#with_traits@0,FactoryBot::StrategySyntaxMethodRegistrar#define_singular_strategy_method@0
def r216 (f : Facts) : Prop := Premise f .dispatch
-- Contract.136.mocha/any_instance: Mocha::ClassMethods#any_instance: reviewed bodies + receiver chain + runtime configuration: Mocha::ClassMethods#any_instance@0
def r217 (f : Facts) : Prop := Premise f .dispatch
-- Contract.137.parslet/rule_blocks: Parslet::ClassMethods#rule: reviewed bodies + receiver chain + runtime configuration: Parslet::ClassMethods#rule@0,Parslet::Atoms::Entity#initialize@0,Parslet::Atoms::Entity#parslet@0
def r218 (f : Facts) : Prop := Premise f .dispatch
-- Contract.140.railties/application_surface: Rails::Application#config: reviewed bodies + receiver chain + runtime configuration: Rails::Application#config@0
def r219 (f : Facts) : Prop := Premise f .dispatch
-- Contract.141.railties/configure_block: %{application}#configure: reviewed bodies + receiver chain + runtime configuration: Rails::Railtie#configure@0
def r220 (f : Facts) : Prop := Premise f .dispatch
-- Contract.142.rspec-expectations/custom_matchers: answers RSpec::Matchers#%{accessor}: reviewed bodies + receiver chain + runtime configuration: RSpec::Matchers::DSL#define@0
def r221 (f : Facts) : Prop := Premise f .dispatch
-- Contract.143.rspec-expectations/custom_matchers: answers RSpec::Matchers#%{accessor}: reviewed bodies + receiver chain + runtime configuration: RSpec::Matchers::DSL#define_negated_matcher@0,RSpec::Matchers.alias_matcher@0,RSpec::Matchers::DSL#alias_matcher@0
def r222 (f : Facts) : Prop := Premise f .dispatch
-- Contract.144.rspec-expectations/custom_matchers: forwards RSpec::Matchers::DSL::Matcher#initialize: reviewed bodies + receiver chain + runtime configuration: RSpec::Matchers::DSL#define@0,RSpec::Matchers::DSL::Matcher#initialize@0,RSpec::Support::WithKeywordsWhenNeeded#class_exec@0,RSpec::Matchers::DSL::Matcher#actual_arg_for@0,RSpec::Matchers::DSL::Macros#match@0,RSpec::Matchers::DSL::Macros#failure_message@0,RSpec::Matchers::DSL::Macros#define_user_override@0
def r223 (f : Facts) : Prop := Premise f .dispatch
-- Contract.145.rspec-expectations/predicate_matchers: answers RSpec::Matchers#%{accessor}: reviewed bodies + receiver chain + runtime configuration: RSpec::Matchers#method_missing@0
def r224 (f : Facts) : Prop := Premise f .dispatch
-- Contract.146.rspec-rails/spec_groups: reviewed bodies + receiver chain + runtime configuration: RSpec::Rails.add_test_type_configurations@0,RSpec::Rails.initialize_configuration@0,RSpec::Rails#infer_spec_type_from_file_location!@0,ActiveSupport::Concern#append_features@0
def r225 (f : Facts) : Prop := Premise f .dispatch
-- Contract.147.rspec-rails/spec_groups: answers RSpec::Rails::MinitestAssertionAdapter#assert: reviewed bodies + receiver chain + runtime configuration: RSpec::Rails::MinitestAssertionAdapter::ClassMethods#define_assertion_delegators@0,RSpec::Rails::MinitestAssertionAdapter::ClassMethods#assertion_method_names@0,RSpec::Rails::MinitestAssertionAdapter#assertion_delegator@0
def r226 (f : Facts) : Prop := Premise f .dispatch
-- Contract.148.rspec-rails/spec_groups: helper tests RSpec::Rails::HelperExampleGroup: reviewed bodies + receiver chain + runtime configuration: RSpec::Core::Metadata::ExampleGroupHash#described_class@0,RSpec::Rails::HelperExampleGroup::ClassMethods#determine_constant_from_test_name@0,ActionView::TestCase::Behavior::ClassMethods#determine_default_helper_class@0,ActionView::TestCase::Behavior::ClassMethods#helper_class@0,ActionView::TestCase::Behavior::ClassMethods#new@0,ActionView::TestCase::Behavior::ClassMethods#include_helper_modules!@0,AbstractController::Helpers::Resolution#modules_for_helpers@0,AbstractController::Helpers::ClassMethods#helper@0
def r227 (f : Facts) : Prop := Premise f .dispatch
-- Contract.149.rspec-rails/spec_groups: routed tests RSpec::Rails::HelperExampleGroup: reviewed bodies + receiver chain + runtime configuration: ActionView::TestCase::Behavior#setup_with_controller@0,ActionView::TestCase::Behavior#method_missing@0
def r228 (f : Facts) : Prop := Premise f .dispatch
-- Contract.150.turbo-rails/stream_partials: renders Turbo::StreamsHelper#turbo_stream: reviewed bodies + receiver chain + runtime configuration: Turbo::StreamsHelper#turbo_stream@0,Turbo::Streams::TagBuilder#initialize@0,Turbo::Streams::TagBuilder#replace@0,Turbo::Streams::TagBuilder#replace_all@0,Turbo::Streams::TagBuilder#update@0,Turbo::Streams::TagBuilder#update_all@0,Turbo::Streams::TagBuilder#append@0,Turbo::Streams::TagBuilder#append_all@0,Turbo::Streams::TagBuilder#prepend@0,Turbo::Streams::TagBuilder#prepend_all@0,Turbo::Streams::TagBuilder#before@0,Turbo::Streams::TagBuilder#before_all@0,Turbo::Streams::TagBuilder#after@0,Turbo::Streams::TagBuilder#after_all@0,Turbo::Streams::TagBuilder#action@0,Turbo::Streams::TagBuilder#action_all@0,Turbo::Streams::TagBuilder#render_template@0
def r229 (f : Facts) : Prop := Premise f .dispatch
-- Contract.16.actionpack/helper_methods: forwards AbstractController::Helpers::ClassMethods#helper_method: reviewed bodies + receiver chain + runtime configuration: AbstractController::Helpers::ClassMethods#helper_method@0,AbstractController::Helpers::ClassMethods#_helpers_for_modification@0,AbstractController::Helpers::ClassMethods#define_helpers_module@0
def r230 (f : Facts) : Prop := Premise f .dispatch
-- Contract.18.actionpack/integration_readers: answers ActionDispatch::Integration::Runner#process: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#method_missing@0,ActionDispatch::Integration::Runner#respond_to_missing?@0,ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0
def r231 (f : Facts) : Prop := Premise f .dispatch
-- Contract.2.actionmailbox/mailbox_mail: ActionMailbox::Base#mail: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActionMailbox::InboundEmail#mail@0,Mail.from_source@0,Mail.new@0
def r232 (f : Facts) : Prop := Premise f .dispatch
-- Contract.24.actionpack/routed_tests: routed tests ActionDispatch::Integration::Runner: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0,ActionDispatch::Integration::Runner#method_missing@0
def r233 (f : Facts) : Prop := Premise f .dispatch
-- Contract.25.actionpack/routed_tests: routed tests ActionDispatch::IntegrationTest: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::Integration::Runner#integration_session@0,ActionDispatch::Integration::Runner#create_session@0,ActionDispatch::Integration::Runner#method_missing@0
def r234 (f : Facts) : Prop := Premise f .dispatch
-- Contract.26.actionpack/routed_tests: routed tests ActionDispatch::SystemTestCase: reviewed bodies + receiver chain + runtime configuration: ActionDispatch::SystemTestCase#url_helpers@0,ActionDispatch::SystemTestCase#method_missing@0
def r235 (f : Facts) : Prop := Premise f .dispatch
-- Contract.28.actionview/helper_tests: helper tests ActionView::TestCase: reviewed bodies + receiver chain + runtime configuration: ActionView::TestCase::Behavior::ClassMethods#tests@0,ActionView::TestCase::Behavior::ClassMethods#determine_default_helper_class@0,ActionView::TestCase::Behavior::ClassMethods#helper_class@0,ActionView::TestCase::Behavior::ClassMethods#new@0,ActionView::TestCase::Behavior::ClassMethods#include_helper_modules!@0,AbstractController::Helpers::Resolution#modules_for_helpers@0,AbstractController::Helpers::ClassMethods#helper@0,ActiveSupport::Testing::ConstantLookup::ClassMethods#determine_constant_from_test_name@0
def r236 (f : Facts) : Prop := Premise f .dispatch
-- Contract.3.actionmailer/mailer_actions: forwards ActionMailer::Base::<<self#method_missing: reviewed bodies + receiver chain + runtime configuration: ActionMailer::Base::<<self#method_missing@0,ActionMailer::Base::<<self#respond_to_missing?@0,ActionMailer::Base::<<self#action_methods@0,AbstractController::Base::<<self#action_methods@0,AbstractController::Base::<<self#action_method_symbols@0,ActionMailer::MessageDelivery#initialize@0,ActionMailer::MessageDelivery#processed_mailer@0
def r237 (f : Facts) : Prop := Premise f .dispatch
-- Contract.33.activerecord-typedstore/store_fields: ActiveRecord::TypedStore::DSL#boolean: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TypedStore::DSL#initialize@0,ActiveRecord::TypedStore::Field#initialize@0
def r238 (f : Facts) : Prop := Premise f .dispatch
-- Contract.34.activerecord-typedstore/store_fields: ActiveRecord::TypedStore::DSL#integer: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TypedStore::DSL#initialize@0,ActiveRecord::TypedStore::Field#initialize@0
def r239 (f : Facts) : Prop := Premise f .dispatch
-- Contract.35.activerecord-typedstore/store_fields: ActiveRecord::TypedStore::DSL#string: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TypedStore::DSL#initialize@0,ActiveRecord::TypedStore::Field#initialize@0
def r240 (f : Facts) : Prop := Premise f .dispatch
-- Contract.36.activerecord-typedstore/store_fields: ActiveRecord::TypedStore::Extension#typed_store: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TypedStore::Extension#typed_store@0,ActiveRecord::TypedStore::DSL#initialize@0
def r241 (f : Facts) : Prop := Premise f .dispatch
-- Contract.37.activerecord/column_writes: writes ActiveRecord::AttributeMethods::Write#_write_attribute: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::AttributeMethods::Write#_write_attribute@0,ActiveRecord::AttributeMethods::Write::ClassMethods#define_method_attribute=@0,ActiveRecord::ReadonlyAttributes::HasReadonlyAttributes#_write_attribute@0,ActiveModel::AttributeSet#write_from_user@0,ActiveRecord::Associations::Builder::Association.define_readers@0,ActiveRecord::Associations::SingularAssociation#reader@0,ActiveRecord::Associations::Association#stale_target?@0,ActiveRecord::Associations::BelongsToAssociation#stale_state@0
def r242 (f : Facts) : Prop := Premise f .dispatch
-- Contract.38.activerecord/delegated_types: %{model}#%{singular}: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::DelegatedType#define_delegated_type_methods@0,ActiveRecord::Associations::BelongsToPolymorphicAssociation#klass@0,ActiveRecord::Inheritance::ClassMethods#polymorphic_class_for@0
def r243 (f : Facts) : Prop := Premise f .dispatch
-- Contract.39.activerecord/delegated_types: %{model}#%{singular}?: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::DelegatedType#define_delegated_type_methods@0
def r244 (f : Facts) : Prop := Premise f .dispatch
-- Contract.4.actionmailer/mailer_mail: ActionMailer::Base#mail: reviewed bodies + receiver chain + runtime configuration: ActionMailer::Base#mail@0,Mail.new@0
def r245 (f : Facts) : Prop := Premise f .dispatch
-- Contract.40.activerecord/fixture_readers: answers ActiveSupport::TestCase#%{accessor}: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TestFixtures#method_missing@0,ActiveRecord::TestFixtures#active_record_fixture@0,ActiveRecord::TestFixtures#access_fixture@0,ActiveRecord::TestFixtures::ClassMethods#fixtures@0,ActiveRecord::TestFixtures::ClassMethods#setup_fixture_accessors@0,ActiveRecord::Fixture#find@0,ActiveRecord::FixtureSet#read_fixture_files@0,ActiveRecord::FixtureSet#default_fixture_model_class@0,ActiveRecord::FixtureSet::<<self#default_fixture_model_name@0
def r246 (f : Facts) : Prop := Premise f .dispatch
-- Contract.41.activerecord/fixture_readers: answers ActiveSupport::TestCase#%{accessor}: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::TestFixtures#method_missing@0,ActiveRecord::TestFixtures#active_record_fixture@0,ActiveRecord::TestFixtures#access_fixture@0,ActiveRecord::TestFixtures::ClassMethods#fixtures@0,ActiveRecord::TestFixtures::ClassMethods#setup_fixture_accessors@0,ActiveRecord::Fixture#find@0,ActiveRecord::FixtureSet#read_fixture_files@0,ActiveRecord::FixtureSet#default_fixture_model_class@0,ActiveRecord::FixtureSet::<<self#default_fixture_model_name@0
def r247 (f : Facts) : Prop := Premise f .dispatch
-- Contract.42.activerecord/integer_keys: string ids: reviewed bodies + receiver chain + runtime configuration: ActiveModel::Type::Integer#serialize@0,ActiveModel::Attribute#_value_for_database@0,ActiveRecord::Core::ClassMethods#find@0,ActiveRecord::Core::ClassMethods#cached_find_by@0,ActiveRecord::StatementCache::BindMap#bind@0,ActiveRecord::StatementCache#execute@0,ActiveRecord::Relation::QueryAttribute#with_cast_value@0,ActiveRecord::Relation::QueryAttribute#value_for_database@0,ActiveRecord::PredicateBuilder#build_bind_attribute@0,ActiveRecord::PredicateBuilder::BasicObjectHandler#call@0,Arel::Nodes::HomogeneousIn#casted_values@0,ActiveRecord::FinderMethods#find@0,ActiveRecord::FinderMethods#find_with_ids@0,ActiveRecord::FinderMethods#find_one@0,ActiveRecord::FinderMethods#find_some@0,ActiveRecord::FinderMethods#find_some_ordered@0,ActiveRecord::FinderMethods#cast_primary_key@0,ActiveRecord::Associations::CollectionProxy#find@0,ActiveRecord::Associations::CollectionAssociation#find@0,ActiveRecord::Associations::CollectionAssociation#find_by_scan@0
def r248 (f : Facts) : Prop := Premise f .dispatch
-- Contract.43.activerecord/migrations: ActiveRecord::Migration::Compatibility::V5_0#create_table: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0,ActiveRecord::Migration::Current#create_table@0,ActiveRecord::Migration::Current#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V8_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_1#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V4_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#create_table@0,ActiveRecord::Migration::Compatibility::V5_1#create_table@0,ActiveRecord::Migration::Compatibility::V5_0#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#build_create_table_definition@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::SQLite3::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table@0
def r249 (f : Facts) : Prop := Premise f .dispatch
-- Contract.44.activerecord/migrations: ActiveRecord::Migration::Compatibility::V5_1#create_table: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0,ActiveRecord::Migration::Current#create_table@0,ActiveRecord::Migration::Current#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V8_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_1#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V4_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#create_table@0,ActiveRecord::Migration::Compatibility::V5_1#create_table@0,ActiveRecord::Migration::Compatibility::V5_0#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#build_create_table_definition@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::SQLite3::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table@0
def r250 (f : Facts) : Prop := Premise f .dispatch
-- Contract.45.activerecord/migrations: ActiveRecord::Migration::Compatibility::V7_0#create_table: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0,ActiveRecord::Migration::Current#create_table@0,ActiveRecord::Migration::Current#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V8_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_1#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V4_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#create_table@0,ActiveRecord::Migration::Compatibility::V5_1#create_table@0,ActiveRecord::Migration::Compatibility::V5_0#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#build_create_table_definition@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::SQLite3::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table@0
def r251 (f : Facts) : Prop := Premise f .dispatch
-- Contract.46.activerecord/migrations: ActiveRecord::Migration::Current#change_table: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0,ActiveRecord::Migration::Current#change_table@0,ActiveRecord::Migration::Current#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V8_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_1#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V4_2#compatible_table_definition@0,ActiveRecord::Migration::CommandRecorder#change_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#change_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#update_table_definition@0,ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements#update_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#update_table_definition@0
def r252 (f : Facts) : Prop := Premise f .dispatch
-- Contract.47.activerecord/migrations: ActiveRecord::Migration::Current#create_table: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0,ActiveRecord::Migration::Current#create_table@0,ActiveRecord::Migration::Current#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V8_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_1#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V6_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V5_0#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V4_2#compatible_table_definition@0,ActiveRecord::Migration::Compatibility::V7_0#create_table@0,ActiveRecord::Migration::Compatibility::V5_1#create_table@0,ActiveRecord::Migration::Compatibility::V5_0#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table@0,ActiveRecord::ConnectionAdapters::SchemaStatements#build_create_table_definition@0,ActiveRecord::ConnectionAdapters::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::SQLite3::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::PostgreSQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table_definition@0,ActiveRecord::ConnectionAdapters::MySQL::SchemaStatements#create_table@0
def r253 (f : Facts) : Prop := Premise f .dispatch
-- Contract.49.activerecord/migrations: ActiveRecord::Schema::Definition::ClassMethods#define: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Schema::Definition::ClassMethods#define@0,ActiveRecord::Schema::Definition#define@0,ActiveRecord::Schema.[]@0
def r254 (f : Facts) : Prop := Premise f .dispatch
-- Contract.50.activerecord/migrations: answers ActiveRecord::Migration#%{statement}: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Migration#method_missing@0,ActiveRecord::Migration#execution_strategy@0,ActiveRecord::Migration#connection@0,ActiveRecord::Migration#compatibility_behavior@0,ActiveRecord::Migration#execute_operation@0,ActiveRecord::Migration::CompatibilityBehavior#method_missing@0,ActiveRecord::Migration::DefaultStrategy#method_missing@0,ActiveRecord::Migration::DefaultStrategy#connection@0
def r255 (f : Facts) : Prop := Premise f .dispatch
-- Contract.54.activerecord/record_finders: %{model}::<<self#last!: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#last!@0,ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r256 (f : Facts) : Prop := Premise f .dispatch
-- Contract.55.activerecord/record_finders: %{model}::<<self#take: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r257 (f : Facts) : Prop := Premise f .dispatch
-- Contract.56.activerecord/record_finders: %{model}::<<self#take!: reviewed bodies + receiver chain + runtime configuration: Module#delegate@0,ActiveSupport::Delegation::<<self#generate@0,ActiveRecord::Scoping::Named::ClassMethods#all@0,ActiveRecord::FinderMethods#take!@0,ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r258 (f : Facts) : Prop := Premise f .dispatch
-- Contract.60.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#last!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#last!@0,ActiveRecord::Associations::CollectionProxy#last@0,ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0,ActiveRecord::Associations::CollectionProxy#find_nth_with_limit@0
def r259 (f : Facts) : Prop := Premise f .dispatch
-- Contract.61.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#take: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Associations::CollectionProxy#take@0,ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r260 (f : Facts) : Prop := Premise f .dispatch
-- Contract.62.activerecord/record_finders: %{model}::ActiveRecord_Associations_CollectionProxy#take!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#take!@0,ActiveRecord::Associations::CollectionProxy#take@0,ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r261 (f : Facts) : Prop := Premise f .dispatch
-- Contract.66.activerecord/record_finders: %{model}::ActiveRecord_Relation#last!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#last!@0,ActiveRecord::FinderMethods#last@0,ActiveRecord::FinderMethods#find_last@0,ActiveRecord::FinderMethods#first@0,ActiveRecord::FinderMethods#find_nth@0,ActiveRecord::FinderMethods#find_nth_with_limit@0
def r262 (f : Facts) : Prop := Premise f .dispatch
-- Contract.67.activerecord/record_finders: %{model}::ActiveRecord_Relation#take: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r263 (f : Facts) : Prop := Premise f .dispatch
-- Contract.68.activerecord/record_finders: %{model}::ActiveRecord_Relation#take!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::FinderMethods#take!@0,ActiveRecord::FinderMethods#take@0,ActiveRecord::FinderMethods#find_take@0,ActiveRecord::FinderMethods#find_take_with_limit@0,ActiveRecord::Relation#records@0
def r264 (f : Facts) : Prop := Premise f .dispatch
-- Contract.70.activerecord/record_persistence: %{model}#decrement: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#decrement@0,ActiveRecord::Persistence#increment@0
def r265 (f : Facts) : Prop := Premise f .dispatch
-- Contract.71.activerecord/record_persistence: %{model}#decrement!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#decrement!@0,ActiveRecord::Callbacks#increment!@0,ActiveRecord::Persistence#increment!@0,ActiveRecord::Persistence#increment@0
def r266 (f : Facts) : Prop := Premise f .dispatch
-- Contract.72.activerecord/record_persistence: %{model}#increment: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#increment@0
def r267 (f : Facts) : Prop := Premise f .dispatch
-- Contract.73.activerecord/record_persistence: %{model}#increment!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Callbacks#increment!@0,ActiveRecord::Persistence#increment!@0,ActiveRecord::Persistence#increment@0
def r268 (f : Facts) : Prop := Premise f .dispatch
-- Contract.76.activerecord/record_persistence: %{model}#toggle: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#toggle@0
def r269 (f : Facts) : Prop := Premise f .dispatch
-- Contract.77.activerecord/record_persistence: %{model}#toggle!: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Persistence#toggle!@0,ActiveRecord::Persistence#toggle@0,ActiveRecord::Persistence#update_attribute@0,ActiveRecord::Suppressor#save@0,ActiveRecord::Transactions#save@0,ActiveRecord::Validations#save@0,ActiveRecord::Persistence#save@0,ActiveRecord::Callbacks#create_or_update@0,ActiveRecord::Persistence#create_or_update@0
def r270 (f : Facts) : Prop := Premise f .dispatch
-- Contract.91.activerecord/relation_class_methods: forwards ActiveRecord::Delegation::ClassSpecificRelation#method_missing: reviewed bodies + receiver chain + runtime configuration: ActiveRecord::Delegation::ClassSpecificRelation#method_missing@0,ActiveRecord::Delegation::GeneratedRelationMethods#generate_method@0,ActiveRecord::Relation#scoping@0,ActiveRecord::Relation#_scoping@0
def r271 (f : Facts) : Prop := Premise f .dispatch
-- Guards: all action entries pass callback, no skips
def r272 (f : Facts) : Prop := Premise f .state
-- Parameters.bind: positional keyword rest and forwarding bind correctly
def r273 (f : Facts) : Prop := Premise f .entry
-- Parameters.class: closed public singleton dispatch
def r274 (f : Facts) : Prop := Premise f .entry
-- Parameters.dynamic: indirect invocation and arity never bypass caller inventory
def r275 (f : Facts) : Prop := Premise f .entry
-- Registry.associated: receiver, argument form, adapter and overload match
def r276 (f : Facts) : Prop := Premise f .dispatch
-- Registry.average: no hidden grouping, projection and cast match
def r277 (f : Facts) : Prop := Premise f .dispatch
-- Registry.calculate: no hidden grouping, projection and cast match
def r278 (f : Facts) : Prop := Premise f .dispatch
-- Registry.create_with: receiver, argument form, adapter and overload match
def r279 (f : Facts) : Prop := Premise f .dispatch
-- Registry.decrement: receiver, argument form, adapter and overload match
def r280 (f : Facts) : Prop := Premise f .dispatch
-- Registry.decrement!: callback, abort and joined rollback exits included
def r281 (f : Facts) : Prop := Premise f .dispatch
-- Registry.delete_by: receiver, argument form, adapter and overload match
def r282 (f : Facts) : Prop := Premise f .dispatch
-- Registry.destroy_by: receiver, argument form, adapter and overload match
def r283 (f : Facts) : Prop := Premise f .dispatch
-- Registry.eager_load: receiver, argument form, adapter and overload match
def r284 (f : Facts) : Prop := Premise f .dispatch
-- Registry.find_signed: receiver, argument form, adapter and overload match
def r285 (f : Facts) : Prop := Premise f .dispatch
-- Registry.increment: receiver, argument form, adapter and overload match
def r286 (f : Facts) : Prop := Premise f .dispatch
-- Registry.increment!: callback, abort and joined rollback exits included
def r287 (f : Facts) : Prop := Premise f .dispatch
-- Registry.last!: receiver, argument form, adapter and overload match
def r288 (f : Facts) : Prop := Premise f .dispatch
-- Registry.left_joins: receiver, argument form, adapter and overload match
def r289 (f : Facts) : Prop := Premise f .dispatch
-- Registry.many?: receiver, argument form, adapter and overload match
def r290 (f : Facts) : Prop := Premise f .dispatch
-- Registry.missing: receiver, argument form, adapter and overload match
def r291 (f : Facts) : Prop := Premise f .dispatch
-- Registry.records: receiver, argument form, adapter and overload match
def r292 (f : Facts) : Prop := Premise f .dispatch
-- Registry.reorder: receiver, argument form, adapter and overload match
def r293 (f : Facts) : Prop := Premise f .dispatch
-- Registry.rewhere: receiver, argument form, adapter and overload match
def r294 (f : Facts) : Prop := Premise f .dispatch
-- Registry.sole: receiver, argument form, adapter and overload match
def r295 (f : Facts) : Prop := Premise f .dispatch
-- Registry.sum: no hidden grouping, projection and cast match
def r296 (f : Facts) : Prop := Premise f .dispatch
-- Registry.take: block and arity distinguish scalar, collection and relation
def r297 (f : Facts) : Prop := Premise f .dispatch
-- Registry.take!: receiver, argument form, adapter and overload match
def r298 (f : Facts) : Prop := Premise f .dispatch
-- Registry.toggle: receiver, argument form, adapter and overload match
def r299 (f : Facts) : Prop := Premise f .dispatch
-- Registry.toggle!: callback, abort and joined rollback exits included
def r300 (f : Facts) : Prop := Premise f .dispatch
-- Results.concern: all hosts and overrides represented
def r301 (f : Facts) : Prop := Premise f .dispatch
-- Results.delegate: nil policy and receiver lookup stable
def r302 (f : Facts) : Prop := Premise f .dispatch
-- Results.reader: reader corresponds to field and initialization
def r303 (f : Facts) : Prop := Premise f .state
-- SINGULAR.build_%s: generated target, nil and rollback paths, actual dispatch
def r304 (f : Facts) : Prop := Premise f .dispatch
-- SINGULAR.create_%s: generated target, nil and rollback paths, actual dispatch
def r305 (f : Facts) : Prop := Premise f .dispatch
-- SINGULAR.create_%s!: generated target, nil and rollback paths, actual dispatch
def r306 (f : Facts) : Prop := Premise f .dispatch
-- SINGULAR.reload_%s: generated target, nil and rollback paths, actual dispatch
def r307 (f : Facts) : Prop := Premise f .dispatch
-- SINGULAR.reset_%s: generated target, nil and rollback paths, actual dispatch
def r308 (f : Facts) : Prop := Premise f .dispatch
-- association.held: database constraint plus visible target and saved owner
def r309 (f : Facts) : Prop := Premise f .state
-- association.ids: identity and key serialization stable
def r310 (f : Facts) : Prop := Premise f .state
-- attribute.alias: alias names same cast surface
def r311 (f : Facts) : Prop := Premise f .dispatch
-- attribute.cast: type descriptor agrees with value incl nil
def r312 (f : Facts) : Prop := Premise f .state
-- attribute.store: store keys and serializer stable
def r313 (f : Facts) : Prop := Premise f .state
-- class_methods.union: all extending hosts checked
def r314 (f : Facts) : Prop := Premise f .dispatch
-- contract.answered: reflected owner and reviewed answering body
def r315 (f : Facts) : Prop := Premise f .dispatch
-- controller.macros: block self matches controller
def r316 (f : Facts) : Prop := Premise f .dispatch
-- enum.bang: no absorbed rollback
def r317 (f : Facts) : Prop := Premise f .exit
-- enum.mapping: mapping and exposed key names complete
def r318 (f : Facts) : Prop := Premise f .state
-- enum.predicate: predicate owner unchanged
def r319 (f : Facts) : Prop := Premise f .exit
-- fixture.spec: group helper receiver closed
def r320 (f : Facts) : Prop := Premise f .dispatch
-- module.union: includer set closed
def r321 (f : Facts) : Prop := Premise f .dispatch
-- polymorphic.constructor: no Rails generated builder for polymorphic singular
def r322 (f : Facts) : Prop := Premise f .dispatch
-- proxy.concat: proxy target and transaction outcome including abort
def r323 (f : Facts) : Prop := Premise f .dispatch
-- proxy.replace: proxy target and transaction outcome including abort
def r324 (f : Facts) : Prop := Premise f .dispatch
-- record.data: Data keyword names and frozen state
def r325 (f : Facts) : Prop := Premise f .entry
-- record.generated: reflected generated methods have unique owner
def r326 (f : Facts) : Prop := Premise f .dispatch
-- relation.macros: macro parameter surface known
def r327 (f : Facts) : Prop := Premise f .entry
-- route.polymorphic: helper lookup and URL generation stable
def r328 (f : Facts) : Prop := Premise f .dispatch
-- spec.groups: block self uses expected group
def r329 (f : Facts) : Prop := Premise f .dispatch
-- test.blocks: test DSL runs on instance
def r330 (f : Facts) : Prop := Premise f .dispatch
-- test.self: correct test framework and block self
def r331 (f : Facts) : Prop := Premise f .dispatch
-- unsaved.to_param: persisted and unsaved records separated
def r332 (f : Facts) : Prop := Premise f .state
end Audit.Rows
