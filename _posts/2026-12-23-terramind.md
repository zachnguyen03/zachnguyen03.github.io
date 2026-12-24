---
title: "TerraMind: Generative Multimodality for Earth Observation"
description: "An any-to-any model over radar, optical, land cover and text, plus generated inputs at fine-tuning time."
category: reviews
tags: [remote-sensing, generative, foundation-models]
tldr: "TerraMind pretrains one encoder-decoder on nine aligned Earth observation modalities, mixing discrete tokens and raw pixels as input. Its Thinking-in-Modalities step feeds self-generated modalities to the downstream task, with modest gains."
paper:
  title: "TerraMind: Large-Scale Generative Multimodality for Earth Observation"
  authors: "Jakubik, Yang, Blumenstiel et al."
  venue: "ICCV 2025"
  arxiv: "https://arxiv.org/abs/2504.11171"
  code: "https://github.com/ibm/terramind"
---

## The problem: sparse, multimodal Earth observation

A given place on Earth is rarely observed in every way we would like. Sentinel-2 optical imagery is blocked by clouds, Sentinel-1 radar sees through them but is harder to read, and land-cover maps or captions exist only where someone made them. Most remote sensing foundation models either take one sensor or fuse a fixed set of inputs, and they cannot produce the modalities that are missing.

TerraMind (IBM Research and collaborators, ETH Zurich, ESA Φ-Lab and others) is presented as an any-to-any generative multimodal model for Earth observation: it can take several modalities as input and generate others as output.[^1] Its design follows 4M, a multimodal masked-modeling recipe from computer vision, adapted to geospatial data. The paper also introduces a fine-tuning trick, Thinking-in-Modalities, that we describe below.

## Tokenizers and dual-scale inputs

Pretraining has two stages. First, each modality gets its own tokenizer. The image-like modalities use an autoencoder with finite scalar quantization (FSQ) and a diffusion decoder over 16×16 patches. Vocabularies are 16K, except 4K for land use/land cover (LULC). Captions and coordinates are handled as text with a WordPiece tokenizer. The authors report choosing FSQ over vector quantization because training was more stable.

Second, a symmetric Transformer encoder-decoder is trained to reconstruct masked tokens with a cross-entropy loss. Inputs and targets are random subsets of all available tokens.

The "dual-scale" part is on the input side. Each patch can enter the encoder either as a discrete token or as a pixel patch through a linear projection, while targets are always tokens. The paper describes six pixel-level and eight token-level modalities. Token-level input is a compact, semantic view of a scene, whereas pixel-level input keeps the fine spatial detail that segmentation needs.

## Pretraining on TerraMesh

The data is TerraMesh, built from SSL4EO-S12 and MajorTOM-Core: about 9 million globally distributed samples that the paper describes as spatiotemporally aligned, each 264×264 pixels at 10 m. The paper counts nine core modalities, among them Sentinel-1 radar, Sentinel-2 optical, LULC, NDVI, elevation, captions and coordinates. The captions were generated automatically with LLaVA-Next.

The TerraMind v1-B and v1-L models were pretrained on 500B tokens on 32 A100 GPUs. The paper is inconsistent about the cost of v1-B: Section 4.2 says 6 days and Section 9.2 says 12 days (9,216 GPU hours, which matches 12 days). We therefore quote no figure. Beyond the main models, the authors train a v1-B-single variant that uses Sentinel-2 L2A as its only pixel-level input, with everything else as tokens.

## Thinking-in-Modalities

Because TerraMind can generate modalities, a fine-tuned model need not rely only on what was observed. In Thinking-in-Modalities (TiM), the model first generates additional modalities from the input at the token level and then passes both to the downstream model:

$$\tilde{x} = f_{\text{gen}}(x), \qquad y = f(x, f_{\text{gen}}(x)).$$

The process can be chained, generating further modalities from what has been generated so far:

$$\tilde{x}^{(k+1)} = \tilde{x}^{(k)} \cup f_{\text{gen}}(\tilde{x}^{(k)}), \qquad y = f(\tilde{x}^{(K)}).$$

The authors compare this recursion to chain-of-thought reasoning. The main experiment is water-body mapping on Sen1Floods11, where Sentinel-1 or Sentinel-2 is used to generate an artificial LULC map as an extra input (Section 5.6). A second one, crop mapping on South Africa Crop Type (Section 11.5), also adds generated land cover. As far as we can tell, neither evaluates a long chain of generated modalities.

> In the crop-mapping experiment, the authors note that the generated land-cover data "does not include further information on the location and shape" of crops, so it helps only in a general way.
{: .callout}

## Results

| Setting | Result | Table |
|---|---|---|
| PANGAEA average mIoU, TerraMind v1-B | 58.35 | 6 |
| PANGAEA average mIoU, TerraMind v1-L | 59.57 | 6 |
| PANGAEA average mIoU, CROMA | 55.29 | 6 |
| PANGAEA average mIoU, task-specific U-Net | 57.58 | 6 |
| Sen1Floods11 water IoU, v1-B, S-1 only / with TiM (S-1 + generated LULC) | 68.00 / 72.25 | 8 |
| Sen1Floods11 water IoU, v1-B, S-2 only / with TiM (S-2 + generated LULC) | 82.26 / 84.75 | 8 |
| Zero-shot water IoU, v1-B | 45.40 | 4 |

Beyond these, token-level fusion on Sen1Floods11 (Table 2) improved on late fusion in five of seven input combinations. The highest score, Sentinel-2 plus LULC, is 77.04 against 75.65 for late fusion; the two combinations that lost did so by under one point. For zero-shot water segmentation the text compares 45.40 to the fine-tuned DeCUR result of about 82.2. On few-shot EuroSAT (Table 5) the paper says TerraMind beats other models "by at least 10pp"; against Prithvi 2.0 300M the gap in the table is 9.77 points, so "about 10 points" is the safer reading.

## Caveats and open questions

**The gain over a U-Net is small.** On PANGAEA, TerraMind v1-B averages 0.77 mIoU above a task-specific U-Net (58.35 against 57.58). The paper stresses that TerraMind is the only foundation model it knows of that beats the U-Net across the benchmark, and that the U-Nets are trained from scratch per task. But the average hides a lot: in Table 6 the U-Net is ahead of v1-B on six of nine datasets (BurnSr, Sen1Floods11, FBP, DEN, SN7, AI4Farms), and the largest gap is AI4Farms, 46.34 for the U-Net against 28.12. The v1-B average is carried by large wins on MADOS, PASTIS and CTM-SS. The paper says v1-L gains "approximately 2pp avg. mIoU" over v1-B, with a peak of 5pp on multimodal datasets, whereas the average difference in Table 6 is about 1.2 (58.35 to 59.57).

**TiM gains are modest.** Table 8 shows +4.25 IoU for Sentinel-1 and +2.49 for Sentinel-2 on Sen1Floods11, and the crop-mapping experiment goes from 41.87 to 42.74 mIoU, under one point.

**Generation is not a substitute for observation.** The authors report that generated results are inferior to fine-tuning a specialized model for the task, that on large tiles the model "makes assumptions for hidden areas", and that low-information inputs such as DEM produce artefacts. For Sen1Floods11 pseudo-labels, they write that "the generation of TerraMind does not surpass the inference results of DynamicWorld". In a chained generation example, an early error "ripples down across all other modalities as well".

**Training data is partly synthetic.** In an expert review of 1.3k captions, 69% had no hallucinations; we infer that roughly 31% contained some, but the paper does not state that figure.[^2]

**Tokenizer fragility.** The authors found that high learning rates produced NaN losses, low ones blurry reconstructions, and larger codebooks significant artefacts, which suggests the tokenizer recipe is tuned rather than robust to its settings.

Open questions: whether chained TiM helps on more tasks than water mapping, and how much of the benefit comes from the extra input rather than from the generation itself. The conclusion points to multi-temporal, multi-resolution and hyperspectral data as future extensions.

[^1]: Jakubik et al., ["TerraMind: Large-Scale Generative Multimodality for Earth Observation"](https://arxiv.org/abs/2504.11171), ICCV 2025. arXiv v5.
[^2]: Caption evaluation is in the paper's Section 8; the model's captions are produced from the TerraMesh pipeline with LLaVA-Next.
