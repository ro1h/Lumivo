# Provenance, versions and changes

This is a clean file snapshot of the R4.2 offline native engine; source-manifest.json records the SHA256 and build recipe of every original file. It contains no old Git history. Both targets share one set of required offline base code.

GPU DIS references and ports the OpenCV 5.0 series CPU DIS, including modules/video/src/dis_flow.cpp, variational_refinement.cpp and the DIS OpenCL/interpolation, gradient and grayscale related implementations. Source: https://github.com/opencv/opencv . The Apache-2.0 license at the project root coexists with the BSD copyright notices and disclaimers of individual files; this project keeps those original licenses and does not re-attribute upstream work.

The porting changes include D3D12 resource/descriptor/command organisation, HLSL shaders, parallel patch scheduling, choices of exact floating-point/integer semantics, FFmpeg 7.1 limited RGB24 to OpenCV GRAY input adaptation, the R4.2 RGBA shared-surface entry point, independent per-slot bindings, GPU fence/ownership checks and the integration worker. OpenCV/FFmpeg behaviour mentioned in the source code is an explicit source or compatibility target; identical behaviour with any other version or backend is not guaranteed.

The GPU Block path's current estimator uses a 17×17 integer candidate search and 3×3 SAD, which differs from the inverse search/VR organisation of strict DIS. Development of both paths referenced CPU DIS, so implementation differences cannot be described as proof of having no upstream source. Upstream attribution and the original licenses also apply to the relevant borrowed parts.

The shared infrastructure uses oneVPL, OpenVINO, OpenCL, XeSS/XeFG/XeLL and Windows graphics interfaces through their public APIs. Third-party SDKs, models, runtimes and toolchains are not published here and must be obtained separately under their vendors' terms. There is no NVIDIA SDK source code here.

Some shared source files keep probe naming, which is a historical file organisation; this export removed four unused standalone diagnostic mains and keeps the shared libraries/compatibility paths that the production workers require. The production entry points for strict DIS and Block are as described in README/BUILDING. source-manifest.json keeps both the pre-cleanup original_sha256 and the post-cleanup sha256 to record the source and the deletion boundary.

The project's own additions and modifications are licensed under Apache-2.0 with the rights holder's authorisation; the original rights in upstream code are unchanged, and no exclusive copyright over third-party parts is claimed. Copies of the original licenses are in licenses.
