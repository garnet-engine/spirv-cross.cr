require "./lib_spirv_cross"

# Typed SPIRV-Cross bindings: translate SPIR-V into GLSL, ESSL, MSL or HLSL
# and inspect its resources.
#
# ```
# context = SPIRVCross::Context.new
# compiler = context.compiler(spirv, :msl)
# compiler.set(:msl_version, SPIRVCross.msl_version(2, 1))
# compiler.set(:msl_enable_decoration_binding, true)
# metal = compiler.compile
# ```
#
# A `Context` owns every compiler, reflected name and generated source made
# from it; the wrapper copies strings out before returning them. A context
# and its compilers are not thread-safe: use them from one fiber or thread.
module SPIRVCross
  VERSION = "0.1.0"
  # The SPIR-V magic number, the first word of every module.
  MAGIC = 0x07230203_u32

  class Error < Exception
  end

  # A translation backend.
  enum Backend
    GLSL = 1
    HLSL = 2
    MSL  = 3
    JSON = 5
  end

  # A SPIR-V execution model (shader stage).
  enum ExecutionModel
    Vertex                 = 0
    TessellationControl    = 1
    TessellationEvaluation = 2
    Geometry               = 3
    Fragment               = 4
    GLCompute              = 5
    Kernel                 = 6
  end

  # A SPIR-V decoration that `Compiler` reads or writes.
  enum Decoration
    ArrayStride   =  6
    BuiltIn       = 11
    Location      = 30
    Binding       = 33
    DescriptorSet = 34
    Offset        = 35
  end

  # The resource lists `Compiler#resources` returns.
  enum ResourceType
    UniformBuffer    =  1
    StorageBuffer    =  2
    StageInput       =  3
    StageOutput      =  4
    SubpassInput     =  5
    StorageImage     =  6
    SampledImage     =  7
    AtomicCounter    =  8
    PushConstant     =  9
    SeparateImage    = 10
    SeparateSamplers = 11
    GLPlainUniform   = 15
  end

  # Compiler options (`SPVC_COMPILER_OPTION_*`). Each belongs to one backend
  # or, for the common ones, to all of them.
  enum Option : UInt32
    ForceTemporary                       = 1 | 0x1000000
    FlattenMultidimensionalArrays        = 2 | 0x1000000
    FixupDepthConvention                 = 3 | 0x1000000
    FlipVertexY                          = 4 | 0x1000000
    EmitLineDirectives                   = 37 | 0x1000000
    GLSLSupportNonzeroBaseInstance       = 5 | 0x2000000
    GLSLSeparateShaderObjects            = 6 | 0x2000000
    GLSLEnable420packExtension           = 7 | 0x2000000
    GLSLVersion                          = 8 | 0x2000000
    GLSLEs                               = 9 | 0x2000000
    GLSLVulkanSemantics                  = 10 | 0x2000000
    GLSLEsDefaultFloatPrecisionHighp     = 11 | 0x2000000
    GLSLEsDefaultIntPrecisionHighp       = 12 | 0x2000000
    GLSLEmitPushConstantAsUniformBuffer  = 33 | 0x2000000
    GLSLEmitUniformBufferAsPlainUniforms = 35 | 0x2000000
    HLSLShaderModel                      = 13 | 0x4000000
    MSLVersion                           = 17 | 0x8000000
    MSLPlatform                          = 31 | 0x8000000
    MSLArgumentBuffers                   = 32 | 0x8000000
    MSLEnableDecorationBinding           = 49 | 0x8000000
    MSLForceNativeArrays                 = 51 | 0x8000000

    # The backend this option applies to, or nil for options common to all.
    def backend : Backend?
      case value & 0x0f000000_u32
      when 0x2000000_u32 then Backend::GLSL
      when 0x4000000_u32 then Backend::HLSL
      when 0x8000000_u32 then Backend::MSL
      end
    end
  end

  # The Metal platform an MSL translation targets.
  enum MSLPlatform
    IOS   = 0
    MacOS = 1
  end

  # An entry point: its name and stage.
  record EntryPoint, name : String, model : ExecutionModel

  # A reflected variable, with the IDs needed to query its decorations and type.
  record Resource, id : UInt32, base_type_id : UInt32, type_id : UInt32, name : String

  # A combined image-sampler that `Compiler#build_combined_image_samplers` created.
  record CombinedImageSampler, combined_id : UInt32, image_id : UInt32, sampler_id : UInt32

  # The encoded MSL version, as `SPVC_MAKE_MSL_VERSION`.
  def self.msl_version(major : Int, minor : Int, patch : Int = 0) : UInt32
    (major * 10000 + minor * 100 + patch).to_u32
  end

  # The SPIRV-Cross C API version this library was built from.
  def self.api_version : Tuple(UInt32, UInt32, UInt32)
    LibSPIRVCross.get_version(out major, out minor, out patch)
    {major, minor, patch}
  end

  # Owns the allocations of the compilers made from it.
  class Context
    @handle : LibSPIRVCross::Context
    @closed = false

    def initialize
      result = LibSPIRVCross.context_create(out handle)
      raise Error.new("SPIRV-Cross context creation failed (#{result})") unless result == 0
      @handle = handle
    end

    # Parses *spirv* (a little-endian SPIR-V module) and creates a compiler for *backend*.
    def compiler(spirv : Bytes, backend : Backend) : Compiler
      raise Error.new("Context is closed") if @closed
      words = SPIRVCross.words(spirv)
      check(LibSPIRVCross.context_parse_spirv(@handle, words.to_unsafe, LibC::SizeT.new(words.size), out ir), "parse SPIR-V")
      # Take ownership of the parsed IR: each compiler gets its own parse.
      check(LibSPIRVCross.context_create_compiler(@handle, backend.value, ir, 1, out compiler), "create compiler")
      Compiler.new(self, compiler, backend)
    end

    # Releases every compiler, string and option made from this context.
    def close : Nil
      return if @closed
      @closed = true
      LibSPIRVCross.context_destroy(@handle)
    end

    def closed? : Bool
      @closed
    end

    def finalize
      close
    end

    # The context's most recent error message.
    def last_error : String
      String.new(LibSPIRVCross.context_get_last_error_string(@handle))
    end

    protected def check(result : Int32, action : String) : Nil
      return if result == 0
      raise Error.new("SPIRV-Cross could not #{action}: #{last_error}")
    end

    def to_unsafe : LibSPIRVCross::Context
      @handle
    end
  end

  # Translates one parsed SPIR-V module to one backend.
  #
  # Set options with `#set` before `#compile`. Renames and decoration edits
  # made through `#rename` and `#decorate` apply to the next compile.
  class Compiler
    getter backend : Backend
    @options : LibSPIRVCross::CompilerOptions
    @resources : LibSPIRVCross::Resources?

    protected def initialize(@context : Context, @handle : LibSPIRVCross::Compiler, @backend : Backend)
      @context.check(LibSPIRVCross.compiler_create_compiler_options(@handle, out options), "create compiler options")
      @options = options
    end

    # Sets a Boolean option.
    def set(option : Option, value : Bool) : self
      check_option(option)
      @context.check(LibSPIRVCross.compiler_options_set_bool(@options, option.value, value ? 1_u8 : 0_u8), "set #{option}")
      self
    end

    # Sets an integer option, such as `Option::GLSLVersion` or `Option::MSLVersion`.
    def set(option : Option, value : Int) : self
      check_option(option)
      @context.check(LibSPIRVCross.compiler_options_set_uint(@options, option.value, value.to_u32), "set #{option}")
      self
    end

    # :ditto:
    def set(option : Option, value : MSLPlatform) : self
      set(option, value.value)
    end

    # Translates the module and returns the source.
    def compile : String
      live!
      @context.check(LibSPIRVCross.compiler_install_compiler_options(@handle, @options), "install options")
      @context.check(LibSPIRVCross.compiler_compile(@handle, out source), "compile to #{backend}")
      String.new(source)
    end

    # The module's entry points.
    def entry_points : Array(EntryPoint)
      live!
      @context.check(LibSPIRVCross.compiler_get_entry_points(@handle, out list, out count), "list entry points")
      Array.new(count.to_i) do |index|
        point = list[index]
        EntryPoint.new(String.new(point.name), ExecutionModel.new(point.execution_model))
      end
    end

    # Selects the entry point that `#compile` translates and resources describe.
    def entry_point=(entry : EntryPoint) : EntryPoint
      live!
      @context.check(LibSPIRVCross.compiler_set_entry_point(@handle, entry.name, entry.model.value), "select entry point #{entry.name}")
      @resources = nil
      entry
    end

    # The name *entry* has in translated source, which can differ from its
    # SPIR-V name (MSL reserves `main`, for example).
    def cleansed_name(entry : EntryPoint) : String
      live!
      String.new(LibSPIRVCross.compiler_get_cleansed_entry_point_name(@handle, entry.name, entry.model.value))
    end

    # The stage of the selected entry point.
    def execution_model : ExecutionModel
      live!
      ExecutionModel.new(LibSPIRVCross.compiler_get_execution_model(@handle))
    end

    # The statically used resources of *type* for the selected entry point.
    def resources(type : ResourceType) : Array(Resource)
      live!
      handle = @resources ||= begin
        @context.check(LibSPIRVCross.compiler_create_shader_resources(@handle, out resources), "reflect resources")
        resources
      end
      @context.check(LibSPIRVCross.resources_get_resource_list_for_type(handle, type.value, out list, out count), "list #{type} resources")
      Array.new(count.to_i) do |index|
        item = list[index]
        Resource.new(item.id, item.base_type_id, item.type_id, String.new(item.name))
      end
    end

    # Whether *id* carries *decoration*.
    def decorated?(id : UInt32, decoration : Decoration) : Bool
      live!
      LibSPIRVCross.compiler_has_decoration(@handle, id, decoration.value) != 0
    end

    # The literal argument of *decoration* on *id*, or nil when absent.
    def decoration(id : UInt32, decoration : Decoration) : UInt32?
      decorated?(id, decoration) ? LibSPIRVCross.compiler_get_decoration(@handle, id, decoration.value) : nil
    end

    # Sets *decoration* on *id* to *argument* for the next compile.
    def decorate(id : UInt32, decoration : Decoration, argument : Int) : self
      live!
      LibSPIRVCross.compiler_set_decoration(@handle, id, decoration.value, argument.to_u32)
      self
    end

    # The debug name of *id*, empty when it has none.
    def name(id : UInt32) : String
      live!
      String.new(LibSPIRVCross.compiler_get_name(@handle, id))
    end

    # Renames *id* in translated source.
    def rename(id : UInt32, name : String) : self
      live!
      raise ArgumentError.new("Expected a name without NUL bytes") if name.includes?('\0')
      LibSPIRVCross.compiler_set_name(@handle, id, name)
      self
    end

    # The name of member *index* of struct type *type_id*.
    def member_name(type_id : UInt32, index : Int) : String
      live!
      String.new(LibSPIRVCross.compiler_get_member_name(@handle, type_id, index.to_u32))
    end

    # The literal of *decoration* on member *index* of struct type *type_id*.
    def member_decoration(type_id : UInt32, index : Int, decoration : Decoration) : UInt32
      live!
      LibSPIRVCross.compiler_get_member_decoration(@handle, type_id, index.to_u32, decoration.value)
    end

    # The declared size of a struct type, such as a uniform block, in bytes.
    def struct_size(type_id : UInt32) : Int32
      live!
      type = LibSPIRVCross.compiler_get_type_handle(@handle, type_id)
      @context.check(LibSPIRVCross.compiler_get_declared_struct_size(@handle, type, out size), "size struct #{type_id}")
      size.to_i32
    end

    # Splits separate images and samplers into combined image-samplers, as
    # GLSL needs, and returns the pairs. Call before `#compile`.
    def build_combined_image_samplers : Array(CombinedImageSampler)
      live!
      @context.check(LibSPIRVCross.compiler_build_combined_image_samplers(@handle), "combine image samplers")
      @context.check(LibSPIRVCross.compiler_get_combined_image_samplers(@handle, out list, out count), "list combined samplers")
      Array.new(count.to_i) { |index| CombinedImageSampler.new(list[index].combined_id, list[index].image_id, list[index].sampler_id) }
    end

    private def check_option(option : Option) : Nil
      if (owner = option.backend) && owner != backend
        raise ArgumentError.new("#{option} applies to #{owner}, not #{backend}")
      end
    end

    private def live! : Nil
      raise Error.new("Context is closed") if @context.closed?
    end
  end

  # Reinterprets *spirv* as 32-bit words, checking the module header.
  def self.words(spirv : Bytes) : Slice(UInt32)
    unless spirv.size >= 20 && spirv.size % 4 == 0
      raise Error.new("SPIR-V must be at least 20 bytes and a whole number of words, not #{spirv.size} bytes")
    end
    words = Slice(UInt32).new(spirv.size // 4) { |index| IO::ByteFormat::LittleEndian.decode(UInt32, spirv[index * 4, 4]) }
    raise Error.new("Not a little-endian SPIR-V module (magic 0x#{words[0].to_s(16)})") unless words[0] == MAGIC
    words
  end
end
