### instancing
| field | ARM | PanVK |
|---|---|---|
| Allow merging workgroups | true 50%, false 50% | false 100% |
| Back compare function | Always 100% | Never 100% |
| Blend RT 0 > Round to FB precision | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Reverse issue order | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Swizzle | 1672 (RGBA) 100% | 1546 (BGRA) 100% |
| Draw > Flags 0 > Allow forward pixel to be killed | true 75%, false 25% | true 100% |
| Draw > Flags 0 > Allow forward pixel to kill | true 75%, false 25% | true 100% |
| Draw > Flags 0 > Allow primitive reorder | false 50%, true 50% | false 100% |
| Draw > Flags 0 > Clean Fragment Write | false 75%, true 25% | false 100% |
| Draw > Flags 0 > Front face CCW | true 75%, false 25% | true 100% |
| Draw > Flags 0 > Pixel kill operation | Force Early 75%, Weak Early 25% | Force Early 100% |
| Draw > Flags 0 > ZS update operation | Force Early 75%, Weak Early 25% | Force Early 100% |
| Draw > Vertex array > Packet | false 100% | true 100% |
| Entry 0 > Contains descriptors | false 100% | true 100% |
| Entry 0 > Size > Sampler > Magnify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Minify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Normalized Coordinates | false 100% | true 100% |
| Entry 0 > Size > Sampler > Round to nearest even | false 100% | true 100% |
| Entry 1 > Contains descriptors | false 100% | true 67%, false 33% |
| Entry 2 > Contains descriptors | true 100% | false 100% |
| Fragment Job Payload > Bound Max X | 0 50%, 146 50% | 147 100% |
| Fragment Job Payload > Bound Max Y | 0 50%, 67 50% | 67 100% |
| Framebuffer > Parameters > Blend suppress Inf | true 100% | false 100% |
| Framebuffer > Parameters > Blend suppress NaN | true 100% | false 100% |
| Framebuffer > Parameters > Bound Max X | 0 50%, 2339 50% | 2339 100% |
| Framebuffer > Parameters > Bound Max Y | 1 50%, 1079 50% | 1079 100% |
| Framebuffer > Parameters > Color Buffer Allocation | 0 50%, 1024 50% | 1024 100% |
| Framebuffer > Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Framebuffer > Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Framebuffer > Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Framebuffer > Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Framebuffer > Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Framebuffer > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |
| Job Header () > Type | Malloc vertex 38%, Compute 25%, Fragment 25%, Null 12% | Malloc vertex 60%, Compute 20%, Fragment 20% |
| Parameters > Blend suppress Inf | true 100% | false 100% |
| Parameters > Blend suppress NaN | true 100% | false 100% |
| Parameters > Bound Max X | 0 50%, 2339 50% | 2339 100% |
| Parameters > Bound Max Y | 1 50%, 1079 50% | 1079 100% |
| Parameters > Color Buffer Allocation | 0 50%, 1024 50% | 1024 100% |
| Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Primitive > Allow rotating primitives | false 100% | true 100% |
| S > Write Format | S8 100% | XXX: INVALID 100% |
| Shader Shader > Flush to zero mode | Preserve subnormals 100% | DX11 100% |
| Shader Shader > Preload > R57 | false 91%, true 9% | false 100% |
| Shader Shader > Preload > R58 | false 91%, true 9% | false 100% |
| Shader Shader > Preload > R60 | true 82%, false 18% | true 100% |
| Task axis | Z 100% | X 100% |
| Task increment | 256 50%, 86 50% | 1 100% |
| Tiler Job Payload > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |

Only in ARM's dump: Color Render Targets > Linear RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Dithered Clear; Color Render Targets > Linear RGB Color Render Target 0 > Dithering Enable; Color Render Targets > Linear RGB Color Render Target 0 > Internal Format; Color Render Targets > Linear RGB Color Render Target 0 > Swizzle; Color Render Targets > Linear RGB Color Render Target 0 > Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > Linear RGB Color Render Target 0 > YUV Enable; Color Render Targets > Linear RGB Color Render Target 0 > sRGB; Entry 1 > Size > Attribute > Divisor E; Entry 1 > Size > Attribute > Divisor R; Entry 1 > Size > Attribute > Format (v7); Entry 1 > Size > Attribute > Frequency; Entry 1 > Size > Attribute > Table; Entry 1 > Size > Attribute > Type; Entry 10 > Contains descriptors; Entry 11 > Contains descriptors; Entry 2 > Size > Buffer > Buffer type; Entry 2 > Size > Buffer > Conversion > Format (v7); Entry 2 > Size > Buffer > Conversion > Raw; Entry 2 > Size > Buffer > Type; Entry 2 > Size > Sampler > Clamp integer array indices; Entry 2 > Size > Sampler > Clamp integer coordinates; Entry 2 > Size > Sampler > Compare Function; Entry 2 > Size > Sampler > Magnify cutoff; Entry 2 > Size > Sampler > Magnify nearest; Entry 2 > Size > Sampler > Maximum anisotropy; Entry 2 > Size > Sampler > Minify nearest; Entry 2 > Size > Sampler > Mipmap Mode; Entry 2 > Size > Sampler > Normalized Coordinates; Entry 2 > Size > Sampler > Round to nearest even; Entry 2 > Size > Sampler > Seamless Cube Map; Entry 2 > Size > Sampler > Type; Entry 2 > Size > Sampler > Wrap Mode R; Entry 2 > Size > Sampler > Wrap Mode S; Entry 2 > Size > Sampler > Wrap Mode T; Entry 2 > Size > Sampler > sRGB override

Only in PanVK's dump: Entry 0 > Size > Attribute > Divisor E; Entry 0 > Size > Attribute > Divisor R; Entry 0 > Size > Attribute > Format (v7); Entry 0 > Size > Attribute > Frequency; Entry 0 > Size > Attribute > Table; Entry 0 > Size > Attribute > Type; Entry 1 > Size > Buffer > Buffer type; Entry 1 > Size > Buffer > Conversion > Format (v7); Entry 1 > Size > Buffer > Conversion > Raw; Entry 1 > Size > Buffer > Type; Entry 1 > Size > Sampler > Clamp integer array indices; Entry 1 > Size > Sampler > Clamp integer coordinates; Entry 1 > Size > Sampler > Compare Function; Entry 1 > Size > Sampler > Magnify cutoff; Entry 1 > Size > Sampler > Magnify nearest; Entry 1 > Size > Sampler > Maximum anisotropy; Entry 1 > Size > Sampler > Minify nearest; Entry 1 > Size > Sampler > Mipmap Mode; Entry 1 > Size > Sampler > Normalized Coordinates; Entry 1 > Size > Sampler > Round to nearest even; Entry 1 > Size > Sampler > Seamless Cube Map; Entry 1 > Size > Sampler > Type; Entry 1 > Size > Sampler > Wrap Mode R; Entry 1 > Size > Sampler > Wrap Mode S; Entry 1 > Size > Sampler > Wrap Mode T; Entry 1 > Size > Sampler > sRGB override; Entry 1 > Size > Texture > Depth; Entry 1 > Size > Texture > Dimension; Entry 1 > Size > Texture > Format (v7); Entry 1 > Size > Texture > Minimum level; Entry 1 > Size > Texture > Normalize coordinates; Entry 1 > Size > Texture > Plane 0 > Alpha hint; Entry 1 > Size > Texture > Plane 0 > Compression mode; Entry 1 > Size > Texture > Plane 0 > Plane type; Entry 1 > Size > Texture > Plane 0 > Prefetch; Entry 1 > Size > Texture > Plane 0 > Split block; Entry 1 > Size > Texture > Plane 0 > Tiled header; Entry 1 > Size > Texture > Plane 0 > Type; Entry 1 > Size > Texture > Plane 0 > YTR; Entry 1 > Size > Texture > Plane 1 > Alpha hint
### ssao
| field | ARM | PanVK |
|---|---|---|
| Allow merging workgroups | true 50%, false 50% | false 100% |
| Back compare function | Always 93%, Never 7% | Never 100% |
| Blend RT 0 > Round to FB precision | false 100% | true 100% |
| Blend RT 1 > Round to FB precision | false 100% | true 100% |
| Blend RT 2 > Round to FB precision | false 100% | true 100% |
| CRC > Render Target | 0 75%, 1 25% | 0 100% |
| Color Render Targets > AFBC-Tiled RGB Color Render Target 0 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > AFBC-Tiled RGB Color Render Target 0 > Swizzle | 2848 (R001) 100% | 2336 (R000) 100% |
| Color Render Targets > AFBC-Tiled RGB Color Render Target 1 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > AFBC-Tiled RGB Color Render Target 2 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > U-Tiled RGB Color Render Target 0 > Dithering Enable | false 100% | true 100% |
| Draw > Flags 0 > Allow forward pixel to be killed | true 88%, false 12% | true 100% |
| Draw > Flags 0 > Allow forward pixel to kill | true 88%, false 12% | true 100% |
| Draw > Flags 0 > Allow primitive reorder | true 81%, false 19% | false 100% |
| Draw > Flags 0 > Clean Fragment Write | false 88%, true 12% | false 100% |
| Draw > Flags 0 > Front face CCW | true 88%, false 12% | true 100% |
| Draw > Vertex array > Packet | false 100% | true 100% |
| Entry 0 > Contains descriptors | false 100% | true 100% |
| Entry 0 > Size > Sampler > Magnify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Minify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Normalized Coordinates | false 100% | true 100% |
| Entry 0 > Size > Sampler > Round to nearest even | false 100% | true 100% |
| Entry 1 > Contains descriptors | false 100% | true 95%, false 5% |
| Entry 2 > Contains descriptors | true 100% | false 69%, true 31% |
| Entry 2 > Size > Sampler > Compare Function | Always 100% | Never 100% |
| Entry 2 > Size > Sampler > Magnify nearest | true 100% | false 100% |
| Entry 2 > Size > Sampler > Maximum anisotropy | 1 100% | 8 100% |
| Entry 2 > Size > Sampler > Minify nearest | true 100% | false 100% |
| Entry 2 > Size > Sampler > Mipmap Mode | Trilinear 100% | Performance Trilinear 100% |
| Entry 2 > Size > Sampler > Round to nearest even | false 100% | true 100% |
| Entry 2 > Size > Sampler > Wrap Mode R | Clamp to Edge 89%, Repeat 11% | Mirrored Repeat 100% |
| Entry 2 > Size > Sampler > Wrap Mode S | Clamp to Edge 89%, Repeat 11% | Mirrored Repeat 100% |
| Entry 2 > Size > Sampler > Wrap Mode T | Clamp to Edge 89%, Repeat 11% | Mirrored Repeat 100% |
| Entry 2 > Size > Texture > Format (v7) | RGBA32F RGBA 33%, RGBA8 UNORM RGBA 33%, R8 UNORM RGB1 33% | RGBA8 UNORM RGBA 100% |
| Entry 2 > Size > Texture > Plane 0 > Clump format | RAW128 100% | RAW32 100% |
| Entry 2 > Size > Texture > Plane 0 > Compression mode | R8G8B8A8 50%, R8 50% | R8G8B8A8 100% |
| Entry 2 > Size > Texture > Plane 0 > YTR | true 50%, false 50% | true 100% |
| Entry 3 > Contains descriptors | true 88%, false 12% | false 100% |
| Fragment Job Payload > Bound Max X | 0 50%, 146 38%, 73 12% | 146 100% |
| Fragment Job Payload > Bound Max Y | 0 50%, 67 38%, 33 12% | 67 100% |
| Framebuffer > Parameters > Blend suppress Inf | true 100% | false 100% |
| Framebuffer > Parameters > Blend suppress NaN | true 100% | false 100% |
| Framebuffer > Parameters > Bound Max X | 2339 38%, 1 38%, 13 12%, 1169 12% | 2339 100% |
| Framebuffer > Parameters > Bound Max Y | 1 50%, 1079 38%, 539 12% | 1079 100% |
| Framebuffer > Parameters > Color Buffer Allocation | 0 50%, 1024 38%, 6144 12% | 1024 67%, 6144 33% |
| Framebuffer > Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Framebuffer > Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Framebuffer > Parameters > Z Internal Format | D16 75%, D32 25% | D24 67%, D32 33% |
| Framebuffer > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |
| Job Header () > Barrier | false 86%, true 14% | false 100% |
| Job Header () > Type | Malloc vertex 50%, Compute 14%, Fragment 14%, Null 12% ... | Malloc vertex 82%, Compute 9%, Fragment 9% |
| Parameters > Blend suppress Inf | true 100% | false 100% |
| Parameters > Blend suppress NaN | true 100% | false 100% |
| Parameters > Bound Max X | 2339 38%, 1 38%, 13 12%, 1169 12% | 2339 100% |
| Parameters > Bound Max Y | 1 50%, 1079 38%, 539 12% | 1079 100% |
| Parameters > Color Buffer Allocation | 0 50%, 1024 38%, 6144 12% | 1024 67%, 6144 33% |
| Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Parameters > Z Internal Format | D16 75%, D32 25% | D24 67%, D32 33% |
| Primitive > Allow rotating primitives | false 100% | true 100% |
| S > Clean Tile Write Enable | true 50%, false 50% | true 100% |
| S > Write Format | S8 100% | XXX: INVALID 100% |
| Shader Shader > Flush to zero mode | Preserve subnormals 100% | DX11 100% |
| Shader Shader > Preload > R57 | false 96%, true 4% | false 100% |
| Shader Shader > Preload > R60 | true 91%, false 9% | true 100% |
| Task axis | Z 100% | X 100% |
| Task increment | 256 88%, 11 12% | 1 100% |
| Tiler Job Payload > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |
| ZS > Block Format | AFBC Tiled 50%, No Write 50% | AFBC Tiled 100% |
| ZS > Clean Tile Write Enable | true 50%, false 50% | true 100% |
| ZS > Write Format | D32 50%, D16 50% | D32 100% |

Only in ARM's dump: Color Render Targets > AFBC RGB Color Render Target 0 > Alpha hint; Color Render Targets > AFBC RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Compression mode; Color Render Targets > AFBC RGB Color Render Target 0 > Dithered Clear; Color Render Targets > AFBC RGB Color Render Target 0 > Dithering Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Front buffer; Color Render Targets > AFBC RGB Color Render Target 0 > Internal Format; Color Render Targets > AFBC RGB Color Render Target 0 > Reverse issue order; Color Render Targets > AFBC RGB Color Render Target 0 > Split block; Color Render Targets > AFBC RGB Color Render Target 0 > Swizzle; Color Render Targets > AFBC RGB Color Render Target 0 > Wide block; Color Render Targets > AFBC RGB Color Render Target 0 > Write Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > AFBC RGB Color Render Target 0 > YUV Enable; Color Render Targets > AFBC RGB Color Render Target 0 > YUV Transform; Color Render Targets > AFBC RGB Color Render Target 0 > sRGB; Color Render Targets > Linear RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Dithered Clear; Color Render Targets > Linear RGB Color Render Target 0 > Dithering Enable; Color Render Targets > Linear RGB Color Render Target 0 > Internal Format; Color Render Targets > Linear RGB Color Render Target 0 > Swizzle; Color Render Targets > Linear RGB Color Render Target 0 > Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > Linear RGB Color Render Target 0 > YUV Enable; Color Render Targets > Linear RGB Color Render Target 0 > sRGB; Entry 1 > Size > Attribute > Divisor E; Entry 1 > Size > Attribute > Divisor R; Entry 1 > Size > Attribute > Format (v7); Entry 1 > Size > Attribute > Frequency; Entry 1 > Size > Attribute > Table; Entry 1 > Size > Attribute > Type; Entry 10 > Contains descriptors; Entry 11 > Contains descriptors; Entry 2 > Size > Buffer > Buffer type

Only in PanVK's dump: Entry 0 > Size > Attribute > Divisor E; Entry 0 > Size > Attribute > Divisor R; Entry 0 > Size > Attribute > Format (v7); Entry 0 > Size > Attribute > Frequency; Entry 0 > Size > Attribute > Table; Entry 0 > Size > Attribute > Type; Entry 1 > Size > Sampler > Clamp integer array indices; Entry 1 > Size > Sampler > Clamp integer coordinates; Entry 1 > Size > Sampler > Compare Function; Entry 1 > Size > Sampler > Magnify cutoff; Entry 1 > Size > Sampler > Magnify nearest; Entry 1 > Size > Sampler > Maximum anisotropy; Entry 1 > Size > Sampler > Minify nearest; Entry 1 > Size > Sampler > Mipmap Mode; Entry 1 > Size > Sampler > Normalized Coordinates; Entry 1 > Size > Sampler > Round to nearest even; Entry 1 > Size > Sampler > Seamless Cube Map; Entry 1 > Size > Sampler > Type; Entry 1 > Size > Sampler > Wrap Mode R; Entry 1 > Size > Sampler > Wrap Mode S; Entry 1 > Size > Sampler > Wrap Mode T; Entry 1 > Size > Sampler > sRGB override; Entry 1 > Size > Texture > Depth; Entry 1 > Size > Texture > Dimension; Entry 1 > Size > Texture > Format (v7); Entry 1 > Size > Texture > Minimum level; Entry 1 > Size > Texture > Normalize coordinates; Entry 1 > Size > Texture > Plane 0 > Alpha hint; Entry 1 > Size > Texture > Plane 0 > Clump format; Entry 1 > Size > Texture > Plane 0 > Clump ordering; Entry 1 > Size > Texture > Plane 0 > Compression mode; Entry 1 > Size > Texture > Plane 0 > Plane type; Entry 1 > Size > Texture > Plane 0 > Prefetch; Entry 1 > Size > Texture > Plane 0 > Split block; Entry 1 > Size > Texture > Plane 0 > Tiled header; Entry 1 > Size > Texture > Plane 0 > Type; Entry 1 > Size > Texture > Plane 0 > YTR; Entry 1 > Size > Texture > Swizzle; Entry 1 > Size > Texture > Texel interleave; Entry 1 > Size > Texture > Type
### gltfscenerendering
| field | ARM | PanVK |
|---|---|---|
| Allow merging workgroups | true 50%, false 50% | false 100% |
| Back compare function | Always 100% | Never 100% |
| Blend RT 0 > Round to FB precision | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Reverse issue order | false 100% | true 100% |
| Color Render Targets > AFBC RGB Color Render Target 0 > Swizzle | 1672 (RGBA) 100% | 1546 (BGRA) 100% |
| Draw > Flags 0 > Allow forward pixel to be killed | true 96%, false 4% | true 100% |
| Draw > Flags 0 > Allow primitive reorder | true 85%, false 15% | false 100% |
| Draw > Flags 0 > Clean Fragment Write | false 96%, true 4% | false 100% |
| Draw > Flags 0 > Front face CCW | true 96%, false 4% | true 100% |
| Draw > Flags 0 > ZS update operation | Force Early 85%, Force Late 12%, Weak Early 4% | Force Early 88%, Force Late 12% |
| Draw > Vertex array > Packet | false 100% | true 100% |
| Entry 0 > Contains descriptors | false 100% | true 100% |
| Entry 0 > Size > Sampler > Magnify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Minify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Normalized Coordinates | false 100% | true 100% |
| Entry 0 > Size > Sampler > Round to nearest even | false 100% | true 100% |
| Entry 1 > Contains descriptors | false 100% | true 67%, false 33% |
| Entry 2 > Contains descriptors | true 100% | false 67%, true 33% |
| Entry 3 > Contains descriptors | true 96%, false 4% | false 100% |
| Fragment Job Payload > Bound Max X | 0 50%, 146 50% | 147 100% |
| Fragment Job Payload > Bound Max Y | 0 50%, 67 50% | 67 100% |
| Framebuffer > Parameters > Blend suppress Inf | true 100% | false 100% |
| Framebuffer > Parameters > Blend suppress NaN | true 100% | false 100% |
| Framebuffer > Parameters > Bound Max X | 0 50%, 2339 50% | 2339 100% |
| Framebuffer > Parameters > Bound Max Y | 1 50%, 1079 50% | 1079 100% |
| Framebuffer > Parameters > Color Buffer Allocation | 0 50%, 1024 50% | 1024 100% |
| Framebuffer > Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Framebuffer > Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Framebuffer > Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Framebuffer > Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Framebuffer > Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Framebuffer > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |
| Job Header () > Type | Malloc vertex 83%, Compute 7%, Fragment 7%, Null 3% | Malloc vertex 93%, Compute 4%, Fragment 4% |
| Parameters > Blend suppress Inf | true 100% | false 100% |
| Parameters > Blend suppress NaN | true 100% | false 100% |
| Parameters > Bound Max X | 0 50%, 2339 50% | 2339 100% |
| Parameters > Bound Max Y | 1 50%, 1079 50% | 1079 100% |
| Parameters > Color Buffer Allocation | 0 50%, 1024 50% | 1024 100% |
| Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Primitive > Allow rotating primitives | false 100% | true 100% |
| S > Write Format | S8 100% | XXX: INVALID 100% |
| Shader Shader > Flush to zero mode | Preserve subnormals 100% | DX11 100% |
| Shader Shader > Preload > R57 | false 99%, true 1% | false 100% |
| Shader Shader > Preload > R60 | true 97%, false 3% | true 100% |
| Shader Shader > Register allocation | 32 Per Thread 99%, 64 Per Thread 1% | 32 Per Thread 100% |
| Task axis | Z 100% | X 100% |
| Task increment | 256 50%, 11 50% | 1 100% |
| Tiler Job Payload > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |

Only in ARM's dump: Color Render Targets > Linear RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Dithered Clear; Color Render Targets > Linear RGB Color Render Target 0 > Dithering Enable; Color Render Targets > Linear RGB Color Render Target 0 > Internal Format; Color Render Targets > Linear RGB Color Render Target 0 > Swizzle; Color Render Targets > Linear RGB Color Render Target 0 > Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > Linear RGB Color Render Target 0 > YUV Enable; Color Render Targets > Linear RGB Color Render Target 0 > sRGB; Entry 1 > Size > Attribute > Divisor E; Entry 1 > Size > Attribute > Divisor R; Entry 1 > Size > Attribute > Format (v7); Entry 1 > Size > Attribute > Frequency; Entry 1 > Size > Attribute > Table; Entry 1 > Size > Attribute > Type; Entry 10 > Contains descriptors; Entry 11 > Contains descriptors; Entry 2 > Size > Buffer > Buffer type; Entry 2 > Size > Buffer > Conversion > Format (v7); Entry 2 > Size > Buffer > Conversion > Raw; Entry 2 > Size > Buffer > Type; Entry 2 > Size > Type; Entry 3 > Size > Sampler > Clamp integer array indices; Entry 3 > Size > Sampler > Clamp integer coordinates; Entry 3 > Size > Sampler > Compare Function; Entry 3 > Size > Sampler > Magnify cutoff; Entry 3 > Size > Sampler > Magnify nearest; Entry 3 > Size > Sampler > Maximum anisotropy; Entry 3 > Size > Sampler > Minify nearest; Entry 3 > Size > Sampler > Mipmap Mode; Entry 3 > Size > Sampler > Normalized Coordinates; Entry 3 > Size > Sampler > Round to nearest even; Entry 3 > Size > Sampler > Seamless Cube Map; Entry 3 > Size > Sampler > Type; Entry 3 > Size > Sampler > Wrap Mode R; Entry 3 > Size > Sampler > Wrap Mode S; Entry 3 > Size > Sampler > Wrap Mode T

Only in PanVK's dump: Entry 0 > Size > Attribute > Divisor E; Entry 0 > Size > Attribute > Divisor R; Entry 0 > Size > Attribute > Format (v7); Entry 0 > Size > Attribute > Frequency; Entry 0 > Size > Attribute > Table; Entry 0 > Size > Attribute > Type; Entry 1 > Size > Buffer > Buffer type; Entry 1 > Size > Buffer > Conversion > Format (v7); Entry 1 > Size > Buffer > Conversion > Raw; Entry 1 > Size > Buffer > Type; Entry 2 > Size > Sampler > Clamp integer array indices; Entry 2 > Size > Sampler > Clamp integer coordinates; Entry 2 > Size > Sampler > Compare Function; Entry 2 > Size > Sampler > Magnify cutoff; Entry 2 > Size > Sampler > Magnify nearest; Entry 2 > Size > Sampler > Maximum anisotropy; Entry 2 > Size > Sampler > Minify nearest; Entry 2 > Size > Sampler > Mipmap Mode; Entry 2 > Size > Sampler > Normalized Coordinates; Entry 2 > Size > Sampler > Round to nearest even; Entry 2 > Size > Sampler > Seamless Cube Map; Entry 2 > Size > Sampler > Type; Entry 2 > Size > Sampler > Wrap Mode R; Entry 2 > Size > Sampler > Wrap Mode S; Entry 2 > Size > Sampler > Wrap Mode T; Entry 2 > Size > Sampler > sRGB override; Entry 2 > Size > Texture > Depth; Entry 2 > Size > Texture > Dimension; Entry 2 > Size > Texture > Format (v7); Entry 2 > Size > Texture > Minimum level; Entry 2 > Size > Texture > Normalize coordinates; Entry 2 > Size > Texture > Plane 0 > Alpha hint; Entry 2 > Size > Texture > Plane 0 > Clump format; Entry 2 > Size > Texture > Plane 0 > Clump ordering; Entry 2 > Size > Texture > Plane 0 > Compression mode; Entry 2 > Size > Texture > Plane 0 > Plane type; Entry 2 > Size > Texture > Plane 0 > Prefetch; Entry 2 > Size > Texture > Plane 0 > Split block; Entry 2 > Size > Texture > Plane 0 > Tiled header; Entry 2 > Size > Texture > Plane 0 > Type
### deferred
| field | ARM | PanVK |
|---|---|---|
| Allow merging workgroups | true 50%, false 50% | false 100% |
| Back compare function | Always 100% | Never 100% |
| Blend RT 0 > Internal > Fixed-Function > Conversion > Format (v7) | RGBA16F RGBA 67%, RGBA8 TB RGBA 33% | RGBA16F RGBA 100% |
| Blend RT 0 > Round to FB precision | false 100% | true 100% |
| Blend RT 1 > Round to FB precision | false 100% | true 100% |
| Blend RT 2 > Round to FB precision | false 100% | true 100% |
| CRC > Render Target | 2 50%, 0 50% | 0 100% |
| Color Render Targets > AFBC-Tiled RGB Color Render Target 2 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > U-Tiled RGB Color Render Target 0 > Dithering Enable | false 100% | true 100% |
| Color Render Targets > U-Tiled RGB Color Render Target 1 > Dithering Enable | false 100% | true 100% |
| Draw > Flags 0 > Allow forward pixel to be killed | true 60%, false 40% | true 100% |
| Draw > Flags 0 > Allow forward pixel to kill | true 60%, false 40% | true 100% |
| Draw > Flags 0 > Allow primitive reorder | true 60%, false 40% | false 100% |
| Draw > Flags 0 > Clean Fragment Write | false 60%, true 40% | false 100% |
| Draw > Flags 0 > Cull back face | false 60%, true 40% | true 100% |
| Draw > Flags 0 > Cull front face | false 80%, true 20% | false 100% |
| Draw > Flags 0 > Front face CCW | true 60%, false 40% | true 100% |
| Draw > Flags 0 > Pixel kill operation | Force Early 60%, Weak Early 40% | Force Early 100% |
| Draw > Flags 0 > ZS update operation | Force Early 60%, Weak Early 40% | Force Early 100% |
| Draw > Vertex array > Packet | false 100% | true 100% |
| Entry 0 > Contains descriptors | false 100% | true 100% |
| Entry 0 > Size > Sampler > Magnify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Minify nearest | true 100% | false 100% |
| Entry 0 > Size > Sampler > Normalized Coordinates | false 100% | true 100% |
| Entry 0 > Size > Sampler > Round to nearest even | false 100% | true 100% |
| Entry 1 > Contains descriptors | false 100% | true 100% |
| Entry 2 > Contains descriptors | true 100% | false 100% |
| Fragment Job Payload > Bound Max X | 0 50%, 127 25%, 146 25% | 127 100% |
| Fragment Job Payload > Bound Max Y | 0 50%, 127 25%, 67 25% | 127 100% |
| Framebuffer > Parameters > Blend suppress Inf | true 100% | false 100% |
| Framebuffer > Parameters > Blend suppress NaN | true 100% | false 100% |
| Framebuffer > Parameters > Bound Max X | 0 25%, 2047 25%, 1 25%, 2339 25% | 2047 100% |
| Framebuffer > Parameters > Bound Max Y | 1 50%, 2047 25%, 1079 25% | 2047 100% |
| Framebuffer > Parameters > Color Buffer Allocation | 0 50%, 5120 25%, 1024 25% | 5120 100% |
| Framebuffer > Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Framebuffer > Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Framebuffer > Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Framebuffer > Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Framebuffer > Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Framebuffer > Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Framebuffer > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |
| Job Header () > Barrier | false 87%, true 13% | false 100% |
| Job Header () > Type | Compute 27%, Fragment 27%, Null 20%, Malloc vertex 20% ... | Malloc vertex 50%, Compute 25%, Fragment 25% |
| Parameters > Blend suppress Inf | true 100% | false 100% |
| Parameters > Blend suppress NaN | true 100% | false 100% |
| Parameters > Bound Max X | 0 25%, 2047 25%, 1 25%, 2339 25% | 2047 100% |
| Parameters > Bound Max Y | 1 50%, 2047 25%, 1079 25% | 2047 100% |
| Parameters > Color Buffer Allocation | 0 50%, 5120 25%, 1024 25% | 5120 100% |
| Parameters > First provoking vertex | false 50%, true 50% | true 100% |
| Parameters > Has ZS CRC Extension | false 50%, true 50% | true 100% |
| Parameters > Pre Frame 0 | Always 50%, Never 50% | Never 100% |
| Parameters > Tie-Break Rule | 0_IN_180_OUT 100% | MINUS_180_IN_0_OUT 100% |
| Parameters > Z Clear | 0.000000 50%, 1.000000 50% | 1.000000 100% |
| Parameters > Z Internal Format | D16 50%, D32 50% | D32 100% |
| Parameters > Z Write Enable | false 50%, true 50% | true 100% |
| Primitive > Allow rotating primitives | false 100% | true 100% |
| Primitive > Index type | UINT32 67%, None 33% | UINT32 100% |
| S > Write Format | S8 100% | XXX: INVALID 100% |
| Shader Shader > Flush to zero mode | Preserve subnormals 100% | DX11 100% |
| Shader Shader > Preload > R57 | false 85%, true 15% | false 100% |
| Shader Shader > Preload > R58 | false 92%, true 8% | false 100% |
| Shader Shader > Preload > R60 | true 69%, false 31% | true 100% |
| Task axis | Z 100% | X 100% |
| Task increment | 256 75%, 128 25% | 1 100% |
| Tiler Job Payload > Tiler Context > Hierarchy Mask | 170 100% | 255 100% |

Only in ARM's dump: Color Render Targets > AFBC RGB Color Render Target 0 > Alpha hint; Color Render Targets > AFBC RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Compression mode; Color Render Targets > AFBC RGB Color Render Target 0 > Dithered Clear; Color Render Targets > AFBC RGB Color Render Target 0 > Dithering Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Front buffer; Color Render Targets > AFBC RGB Color Render Target 0 > Internal Format; Color Render Targets > AFBC RGB Color Render Target 0 > Reverse issue order; Color Render Targets > AFBC RGB Color Render Target 0 > Split block; Color Render Targets > AFBC RGB Color Render Target 0 > Swizzle; Color Render Targets > AFBC RGB Color Render Target 0 > Wide block; Color Render Targets > AFBC RGB Color Render Target 0 > Write Enable; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback Format; Color Render Targets > AFBC RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > AFBC RGB Color Render Target 0 > YUV Enable; Color Render Targets > AFBC RGB Color Render Target 0 > YUV Transform; Color Render Targets > AFBC RGB Color Render Target 0 > sRGB; Color Render Targets > Linear RGB Color Render Target 0 > Clean Tile Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Dithered Clear; Color Render Targets > Linear RGB Color Render Target 0 > Dithering Enable; Color Render Targets > Linear RGB Color Render Target 0 > Internal Format; Color Render Targets > Linear RGB Color Render Target 0 > Swizzle; Color Render Targets > Linear RGB Color Render Target 0 > Write Enable; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Block Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Float Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback Format; Color Render Targets > Linear RGB Color Render Target 0 > Writeback MSAA; Color Render Targets > Linear RGB Color Render Target 0 > YUV Enable; Color Render Targets > Linear RGB Color Render Target 0 > sRGB; Entry 1 > Size > Attribute > Divisor E; Entry 1 > Size > Attribute > Divisor R; Entry 1 > Size > Attribute > Format (v7); Entry 1 > Size > Attribute > Frequency; Entry 1 > Size > Attribute > Table; Entry 1 > Size > Attribute > Type; Entry 10 > Contains descriptors; Entry 11 > Contains descriptors; Entry 2 > Size > Buffer > Buffer type

Only in PanVK's dump: Entry 0 > Size > Attribute > Divisor E; Entry 0 > Size > Attribute > Divisor R; Entry 0 > Size > Attribute > Format (v7); Entry 0 > Size > Attribute > Frequency; Entry 0 > Size > Attribute > Table; Entry 0 > Size > Attribute > Type; Entry 1 > Size > Sampler > Clamp integer array indices; Entry 1 > Size > Sampler > Clamp integer coordinates; Entry 1 > Size > Sampler > Compare Function; Entry 1 > Size > Sampler > Magnify cutoff; Entry 1 > Size > Sampler > Magnify nearest; Entry 1 > Size > Sampler > Maximum anisotropy; Entry 1 > Size > Sampler > Minify nearest; Entry 1 > Size > Sampler > Mipmap Mode; Entry 1 > Size > Sampler > Normalized Coordinates; Entry 1 > Size > Sampler > Round to nearest even; Entry 1 > Size > Sampler > Seamless Cube Map; Entry 1 > Size > Sampler > Type; Entry 1 > Size > Sampler > Wrap Mode R; Entry 1 > Size > Sampler > Wrap Mode S; Entry 1 > Size > Sampler > Wrap Mode T; Entry 1 > Size > Sampler > sRGB override; Entry 1 > Size > Texture > Depth; Entry 1 > Size > Texture > Dimension; Entry 1 > Size > Texture > Format (v7); Entry 1 > Size > Texture > Minimum level; Entry 1 > Size > Texture > Normalize coordinates; Entry 1 > Size > Texture > Plane 0 > Alpha hint; Entry 1 > Size > Texture > Plane 0 > Compression mode; Entry 1 > Size > Texture > Plane 0 > Plane type; Entry 1 > Size > Texture > Plane 0 > Prefetch; Entry 1 > Size > Texture > Plane 0 > Split block; Entry 1 > Size > Texture > Plane 0 > Tiled header; Entry 1 > Size > Texture > Plane 0 > Type; Entry 1 > Size > Texture > Plane 0 > YTR; Entry 1 > Size > Texture > Plane 1 > Alpha hint; Entry 1 > Size > Texture > Plane 1 > Compression mode; Entry 1 > Size > Texture > Plane 1 > Plane type; Entry 1 > Size > Texture > Plane 1 > Prefetch; Entry 1 > Size > Texture > Plane 1 > Split block
