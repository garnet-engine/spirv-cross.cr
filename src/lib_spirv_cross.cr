{% if flag?(:darwin) %}
  @[Link(ldflags: "#{__DIR__}/../native/libspirv-cross.a")]
  @[Link("c++")]
{% elsif flag?(:win32) %}
  @[Link(ldflags: "#{__DIR__}/../native/spirv-cross.lib")]
{% else %}
  @[Link(ldflags: "#{__DIR__}/../native/libspirv-cross.a -lstdc++")]
{% end %}
# Raw bindings to the SPIRV-Cross C API (`spirv_cross_c.h`, C API 0.68).
#
# Prefer the typed `SPIRVCross` wrapper. Every pointer returned here is owned
# by its `Context` and stays valid until that context is destroyed.
lib LibSPIRVCross
  alias Context = Void*
  alias ParsedIR = Void*
  alias Compiler = Void*
  alias CompilerOptions = Void*
  alias Resources = Void*
  alias Type = Void*
  alias Set = Void*
  alias ErrorCallback = Void*, UInt8* -> Void

  struct ReflectedResource
    id : UInt32
    base_type_id : UInt32
    type_id : UInt32
    name : UInt8*
  end

  struct EntryPoint
    execution_model : Int32
    name : UInt8*
  end

  struct CombinedImageSampler
    combined_id : UInt32
    image_id : UInt32
    sampler_id : UInt32
  end

  fun get_version = spvc_get_version(major : UInt32*, minor : UInt32*, patch : UInt32*) : Void
  fun context_create = spvc_context_create(context : Context*) : Int32
  fun context_destroy = spvc_context_destroy(context : Context) : Void
  fun context_release_allocations = spvc_context_release_allocations(context : Context) : Void
  fun context_get_last_error_string = spvc_context_get_last_error_string(context : Context) : UInt8*
  fun context_parse_spirv = spvc_context_parse_spirv(context : Context, spirv : UInt32*, word_count : LibC::SizeT, parsed_ir : ParsedIR*) : Int32
  fun context_create_compiler = spvc_context_create_compiler(context : Context, backend : Int32, parsed_ir : ParsedIR, mode : Int32, compiler : Compiler*) : Int32

  fun compiler_create_compiler_options = spvc_compiler_create_compiler_options(compiler : Compiler, options : CompilerOptions*) : Int32
  fun compiler_options_set_bool = spvc_compiler_options_set_bool(options : CompilerOptions, option : UInt32, value : UInt8) : Int32
  fun compiler_options_set_uint = spvc_compiler_options_set_uint(options : CompilerOptions, option : UInt32, value : UInt32) : Int32
  fun compiler_install_compiler_options = spvc_compiler_install_compiler_options(compiler : Compiler, options : CompilerOptions) : Int32
  fun compiler_compile = spvc_compiler_compile(compiler : Compiler, source : UInt8**) : Int32

  fun compiler_create_shader_resources = spvc_compiler_create_shader_resources(compiler : Compiler, resources : Resources*) : Int32
  fun resources_get_resource_list_for_type = spvc_resources_get_resource_list_for_type(resources : Resources, type : Int32, list : ReflectedResource**, count : LibC::SizeT*) : Int32

  fun compiler_set_decoration = spvc_compiler_set_decoration(compiler : Compiler, id : UInt32, decoration : Int32, argument : UInt32) : Void
  fun compiler_unset_decoration = spvc_compiler_unset_decoration(compiler : Compiler, id : UInt32, decoration : Int32) : Void
  fun compiler_has_decoration = spvc_compiler_has_decoration(compiler : Compiler, id : UInt32, decoration : Int32) : UInt8
  fun compiler_get_decoration = spvc_compiler_get_decoration(compiler : Compiler, id : UInt32, decoration : Int32) : UInt32
  fun compiler_set_name = spvc_compiler_set_name(compiler : Compiler, id : UInt32, name : UInt8*) : Void
  fun compiler_get_name = spvc_compiler_get_name(compiler : Compiler, id : UInt32) : UInt8*
  fun compiler_get_member_name = spvc_compiler_get_member_name(compiler : Compiler, id : UInt32, index : UInt32) : UInt8*
  fun compiler_get_member_decoration = spvc_compiler_get_member_decoration(compiler : Compiler, id : UInt32, index : UInt32, decoration : Int32) : UInt32

  fun compiler_get_entry_points = spvc_compiler_get_entry_points(compiler : Compiler, entry_points : EntryPoint**, count : LibC::SizeT*) : Int32
  fun compiler_set_entry_point = spvc_compiler_set_entry_point(compiler : Compiler, name : UInt8*, model : Int32) : Int32
  fun compiler_get_cleansed_entry_point_name = spvc_compiler_get_cleansed_entry_point_name(compiler : Compiler, name : UInt8*, model : Int32) : UInt8*
  fun compiler_get_execution_model = spvc_compiler_get_execution_model(compiler : Compiler) : Int32

  fun compiler_build_combined_image_samplers = spvc_compiler_build_combined_image_samplers(compiler : Compiler) : Int32
  fun compiler_get_combined_image_samplers = spvc_compiler_get_combined_image_samplers(compiler : Compiler, samplers : CombinedImageSampler**, count : LibC::SizeT*) : Int32

  fun compiler_get_type_handle = spvc_compiler_get_type_handle(compiler : Compiler, id : UInt32) : Type
  fun compiler_get_declared_struct_size = spvc_compiler_get_declared_struct_size(compiler : Compiler, type : Type, size : LibC::SizeT*) : Int32
end
