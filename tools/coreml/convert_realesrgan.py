"""Convert Real-ESRGAN realesr-general-x4v3 to a Core ML model for Lumivo on macOS.

Runs at build time (CI or a developer Mac); end users get the compiled model
inside Lumivo.app and never need Python.

    python3 convert_realesrgan.py --weights realesr-general-x4v3.pth \
        --sha256 <expected> --out RealESRGAN-general-x4v3.mlpackage

Model: SRVGGNetCompact from Real-ESRGAN (https://github.com/xinntao/Real-ESRGAN),
BSD-3-Clause, Copyright (c) 2021 Xintao Wang. The architecture is restated
below (it is a plain stack of 3x3 convolutions), so basicsr is not needed.

The Core ML model takes an RGB image (one of the enumerated 16:9 sizes) and
returns the 4x picture as an RGB image, 0-255.
"""
import argparse
import hashlib
import sys

import coremltools as ct
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

# Model input sizes (width, height). Lumivo scales the source to one of these
# with Metal, runs the model (4x), then scales the result to the output size.
# Larger = more detail kept, slower. Index order = quality preset order.
SIZES = [(480, 270), (640, 360), (960, 540), (1280, 720)]


class SRVGGNetCompact(nn.Module):
    """Real-ESRGAN's compact VGG-style network (realesr-general-x4v3: 64 features, 32 convolutions, PReLU)."""

    def __init__(self, num_feat=64, num_conv=32, upscale=4):
        super().__init__()
        self.upscale = upscale
        self.body = nn.ModuleList([nn.Conv2d(3, num_feat, 3, 1, 1), nn.PReLU(num_parameters=num_feat)])
        for _ in range(num_conv):
            self.body.append(nn.Conv2d(num_feat, num_feat, 3, 1, 1))
            self.body.append(nn.PReLU(num_parameters=num_feat))
        self.body.append(nn.Conv2d(num_feat, 3 * upscale * upscale, 3, 1, 1))
        self.upsampler = nn.PixelShuffle(upscale)

    def forward(self, x):
        out = x
        for layer in self.body:
            out = layer(out)
        out = self.upsampler(out)
        # The network learns the residual over a nearest-neighbour upscale.
        return out + F.interpolate(x, scale_factor=self.upscale, mode="nearest")


class ImageOut(nn.Module):
    """0-1 in (the Core ML image input is scaled by 1/255), 0-255 out for an image output."""

    def __init__(self, net):
        super().__init__()
        self.net = net

    def forward(self, x):
        return torch.clamp(self.net(x) * 255.0, 0.0, 255.0)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--weights", required=True)
    parser.add_argument("--sha256", required=True, help="expected SHA-256 of the weights file")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    digest = hashlib.sha256(open(args.weights, "rb").read()).hexdigest()
    print(f"weights sha256 {digest}")
    if digest != args.sha256.lower():
        sys.exit(f"weights do not match the pinned SHA-256 (expected {args.sha256})")

    state = torch.load(args.weights, map_location="cpu", weights_only=True)
    state = state.get("params_ema", state.get("params", state))
    net = SRVGGNetCompact()
    net.load_state_dict(state, strict=True)
    model = ImageOut(net).eval()

    example = torch.rand(1, 3, SIZES[1][1], SIZES[1][0])
    with torch.no_grad():
        traced = torch.jit.trace(model, example)
        reference = traced(example).numpy()

    shapes = [(1, 3, h, w) for (w, h) in SIZES]
    mlmodel = ct.convert(
        traced,
        convert_to="mlprogram",
        inputs=[ct.ImageType(name="image", shape=ct.EnumeratedShapes(shapes=shapes, default=shapes[1]),
                             scale=1.0 / 255.0, color_layout=ct.colorlayout.RGB)],
        outputs=[ct.ImageType(name="upscaled", color_layout=ct.colorlayout.RGB)],
        compute_precision=ct.precision.FLOAT16,
        minimum_deployment_target=ct.target.macOS14,
    )
    mlmodel.author = "Xintao Wang et al. (Real-ESRGAN); converted for Lumivo"
    mlmodel.license = "BSD-3-Clause, Copyright (c) 2021 Xintao Wang. https://github.com/xinntao/Real-ESRGAN"
    mlmodel.short_description = "Real-ESRGAN realesr-general-x4v3 (SRVGGNetCompact), 4x image upscaling"
    mlmodel.version = "realesr-general-x4v3"
    mlmodel.user_defined_metadata["sizes"] = ",".join(f"{w}x{h}" for (w, h) in SIZES)
    mlmodel.user_defined_metadata["scale"] = "4"
    mlmodel.user_defined_metadata["weights_sha256"] = digest
    mlmodel.save(args.out)

    # The converted model must give the same picture as PyTorch (fp16 tolerance).
    try:
        from PIL import Image
        pixels = (example[0].permute(1, 2, 0).numpy() * 255.0).round().astype(np.uint8)
        result = mlmodel.predict({"image": Image.fromarray(pixels, "RGB")})["upscaled"]
        ours = np.asarray(result.convert("RGB"), dtype=np.float32)
        torch_ref = np.transpose(reference[0], (1, 2, 0))
        # Reference from the exact uint8 input the Core ML model saw.
        with torch.no_grad():
            quantised = torch.from_numpy(pixels).permute(2, 0, 1)[None].float() / 255.0
            torch_ref = np.transpose(traced(quantised).numpy()[0], (1, 2, 0))
        mse = float(np.mean((ours - torch_ref) ** 2))
        psnr = 10 * np.log10(255.0 ** 2 / max(mse, 1e-9))
        print(f"Core ML vs PyTorch: PSNR {psnr:.1f} dB")
        if psnr < 35:
            sys.exit("converted model differs from PyTorch")
    except ImportError:
        print("Pillow missing: Core ML vs PyTorch check skipped")
    print(f"saved {args.out}")


if __name__ == "__main__":
    main()
