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

## The paper at a glance

TerraMind (IBM Research, ETH Zurich, Forschungszentrum Jülich, ESA Φ-Lab, NASA IMPACT and the University of Iceland) is presented as the first any-to-any generative multimodal model for Earth observation (EO): it can take several modalities as input and generate others as output.[^1] A single Transformer encoder-decoder is pretrained on about nine million aligned samples with radar, optical, land cover, elevation, vegetation index, captions and coordinates. Its inputs come at two scales, discrete tokens and raw pixel patches, and a fine-tuning technique called Thinking-in-Modalities (TiM) lets the model generate extra inputs for itself. The weights and code are released (Hugging Face and the GitHub repository linked above).

The authors list their contributions in Section 1:

1. A dual-scale approach to generative multimodal pretraining, using pixel-level and token-level data, which the paper says outperforms other fusion approaches and improves the structure of the embedding space.
2. Thinking in modalities, "similar to chain-of-thought approaches in LLMs", showing that infusing generated data during fine-tuning improves performance.
3. Evidence that TerraMind outperforms other geospatial foundation models in unimodal and multimodal settings.

## Background and problem setting

EO data are spatiotemporally sparse. Sentinel-2 optical imagery is blocked by clouds, Sentinel-1 radar sees through them but is harder to interpret, and products such as land-cover maps or captions exist only where someone produced them. The paper's introduction names this sparsity (low revisit times, weather) as the reason multimodality matters.

Terms used later: a *modality* is one kind of input aligned to the same location: Sentinel-2 L2A (bottom-of-atmosphere reflectance), Sentinel-2 L1C (top-of-atmosphere), Sentinel-2 RGB, Sentinel-1 GRD and RTC (two radar products), land use/land cover (LULC), NDVI (a vegetation index computed from Sentinel-2 bands), a digital elevation model (DEM), a text caption, and coordinates. A *tokenizer* maps a patch of a modality to an integer from a fixed vocabulary, so that it can be treated like a word. *Early fusion* combines modalities at the input of one shared model, *late fusion* combines the outputs or embeddings of separate per-modality models; a *foundation model* here means an encoder pretrained without task labels and then adapted to downstream tasks.

The gap, as the paper frames it (Section 2 and Table 1): earlier multimodal EO models such as CROMA, AnySat, DeCUR and DOFA fuse inputs but are not marked as any-to-any generators in Table 1, and MetaEarth generates only optical imagery. TerraMind is the only row in Table 1 marked for both any-to-any generation and multi-scale features. The design follows 4M, a multimodal masked-modeling recipe from computer vision, adapted to geospatial data.[^2] The practical stakes for remote sensing are filling in missing modalities (for example radar-to-optical under cloud) and using such generated inputs to help a downstream task.

## Method

### Overview

Pretraining has two stages (Section 4): first unimodal tokenizers are trained for each modality, then the encoder-decoder is trained on the tokenized, aligned data with extra pixel-level inputs. After pretraining, the model can generate any modality from any subset of inputs (Section 4.3), and it can be fine-tuned with generated inputs (TiM, Section 4.4). The architecture figure below is the paper's Fig. 1, reproduced from the official repository.

{% include figure.html src="/assets/img/posts/terramind/terramind-architecture.png" caption="Overview of TerraMind: modalities are tokenized, the encoder-decoder learns cross-modal correlations from pixel-level and token-level inputs, and downstream uses include multimodal generation, fine-tuning and Thinking-in-Modalities (TiM). Figure: Jakubik et al., from the official repository (Apache-2.0)." alt="Four-column diagram. Left: the modalities (Sentinel-2 and Sentinel-1 variants, DEM, NDVI, LULC, captions, coordinates). Then modality-wise tokenization into pixel-level and token-level inputs, then the TerraMind encoder and decoder with a cross-entropy loss on sampled target tokens, and finally downstream applications: generation, fine-tuning with a task decoder, and TiM tuning with generated modalities." %}

### Dataset: TerraMesh

The pretraining data, TerraMesh (introduced in a companion paper[^3]), is built on SSL4EO-S12 and MajorTOM-Core, two unlabeled Sentinel-1/Sentinel-2 collections. SSL4EO-S12 has lower geographic coverage but is multi-seasonal; MajorTOM-Core covers most of the land surface at a single timestamp and is subsampled by LULC class and ecoregion. The result is about nine million globally distributed samples, each 264×264 pixels at 10 m. Added modalities: yearly ESRI LULC maps with nine classes (updated with a SEnSeI v2 cloud and ice mask), NDVI from Sentinel-2, Copernicus DEM, coordinates rounded to the nearest quarter degree and stored as strings, and captions produced synthetically by LLaVA-Next from RGB composites. Because the source datasets hold only one Sentinel-1 product, each sample has either GRD or RTC radar, not both.

### Tokenizers

Each image-like modality (S-1, S-2, LULC, NDVI, DEM) has an autoencoder: a ViT-B encoder produces a latent for each 16×16 patch, finite scalar quantization (FSQ)[^4] snaps it to one of N codewords, and a diffusion decoder reconstructs the image from the codes. All vocabularies have 16K entries except LULC with 4K. Captions and coordinates are treated as text with a modified WordPiece tokenizer, where coordinates become special latitude and longitude tokens.

FSQ removes codebook-related loss terms and gave more stable training than vector quantization, although "it did not improve the reconstruction performance in terms of MSE losses" (supplement, Section 10); the diffusion decoder is what allows tokens to be turned back into images for cross-modal generation. The tokenizer is allowed to lose detail, since the aim is grouping semantically similar patches; compression exceeds 3000× on 12-band S-2 images. A reconstruction check (Table 10) gives, for S-2 L2A, SSIM 0.851 and PSNR 27.439, and for S-1 GRD SSIM 0.565.

### Dual-scale encoder-decoder

The backbone is a symmetric Transformer encoder-decoder taken from 4M. What is new is the input side. Each 16×16 area can enter the encoder either as one discrete token or as a pixel patch through a learnable linear projection, as in a ViT. The paper says both describe the same area, "Tokens represent this area via a single discrete integer value, while the image patches describe the same area with the actual floating point sensor data." There are six pixel-level and eight token-level modalities. Targets are generally token-level.

Why both? The paper's argument is that low-level token information enables cross-modal correlation learning while pixel input "accounts for spatial nuances", and that having both lets the model learn correlations between levels of abstraction within a modality. That is the authors' hypothesis; the evidence is indirect (see the ablations below).

### Masked token objective

During pretraining, input and target subsets are sampled from a Dirichlet distribution, and the model reconstructs the masked target tokens. The loss is cross-entropy over the token vocabulary:

$$\mathcal{L}_{\text{CE}} = - \sum_{i=1}^{N} y_i \log(p_i),$$

where $y_i$ is the one-hot true class of token $i$, $p_i$ is the predicted probability for token $i$, and $N$ is the total number of possible tokens, that is, the vocabulary size. The paper then notes that a random model has loss

$$\mathcal{L}_{\text{CE, random}} = - \sum_{i=1}^{N} y_i \log \frac{1}{N} = \log(N),$$

so the natural logarithm of the vocabulary size is the "no learning" reference against which the validation losses in Table 9 are compared (9.68 for the image-like modalities in that table). The authors give three reasons for masked token reconstruction: it familiarizes the model with absent modalities, which they call crucial for usability in EO; it is cheaper because each token compresses a patch by between 250× and 3000× depending on modality; and, without tokenized image-like modalities, learning correlations to text-like modalities would be difficult.

### Generation

For image-like modalities, the decoder receives mask tokens for the target modality and predicts its tokens from the encoded input; the tokenizer's diffusion decoder turns them into an image. Text-like modalities are generated autoregressively. *Chained generation* conditions each new modality on the input and on previously generated ones, which the paper says keeps the outputs consistent.

### Thinking-in-Modalities

TiM is a "recursive fine-tuning and inference technique". Given an input $x$, the model generates extra tokens and the downstream model sees both:

$$\tilde{x} = f_{\text{gen}}(x), \qquad y = f(x, f_{\text{gen}}(x)).$$

Here $x \in X$ is the observed input (say an optical image), $f_{\text{gen}}$ is the learned generative function, $\tilde{x}$ the synthetic modalities generated from $x$, $f$ the downstream model (for example the TerraMind encoder with a segmentation head), and $y$ the output. With several generated modalities the input is augmented recursively:

$$\tilde{x}^{(k+1)} = \tilde{x}^{(k)} \cup f_{\text{gen}}(\tilde{x}^{(k)}), \qquad y = f(\tilde{x}^{(K)}).$$

In this recursion $\tilde{x}^{(k)}$ denotes the input augmented with generated modalities, with $\tilde{x}^{(0)} = x$, and $\cup$ adds newly generated modalities to the set. The step index $k$, the final step $K$ and $\tilde{x}^{(0)} = x$ are our notation, since the paper writes "for $k$ modalities" and does not define them separately. The authors compare this to chain-of-thought reasoning, with the model refining its internal representation, "particularly in scenarios with missing modalities". As far as we can tell, the experiments never run the recursion beyond a single step: both generate one extra modality, LULC.

### Model variants

Three models are trained: v1-B (base backbone), v1-L (large backbone) and v1-B-single, a mostly token-level variant with S-2 L2A as its only pixel-level input, pretrained on a one-million-sample subset. v1-B and v1-L see 500B tokens on 32 NVIDIA A100 GPUs.

## Experimental setup

**Pretraining.** Tokenizers were trained for 100 epochs on 4 GPUs (diffusion decoder with 1000 timesteps). The encoder-decoder used a base learning rate of 2e-4 with cosine annealing over 500B tokens; the global batch size was chosen after comparing 2K, 4K and 8K, but the paper does not say which won. About 30K GPU hours were spent in total on pretraining experiments. The paper is inconsistent about the wall-clock time of v1-B: Section 4.2 says 6 days, Section 9.2 says 12 days on 32 A100s (9,216 GPU hours, which matches 12 days). We therefore quote no figure.

**Fine-tuning benchmark.** The headline evaluation is PANGAEA, a community benchmark. The paper uses nine of its eleven datasets and drops xView2 and BioMassters, on the PANGAEA authors' suggestion, because the TerraMind authors could not reproduce the reported performances. The nine are BurnScars (BurnSr), MADOS, PASTIS, Sen1Floods11, FiveBillionPixels (FBP), DEN, CTM-SS, SpaceNet7 (SN7) and AI4Farms; six are unimodal (marked ∗ in Table 6) and three multimodal (PASTIS, Sen1Floods11, CTM-SS). Metric: mIoU. Pretrained models, TerraMind included, are fine-tuned with a frozen encoder and an UperNet head; the U-Net and ViT baselines are trained from scratch for each task (Table 6 caption, Section 11.3).[^5]

**Other evaluations.** Zero-shot and fine-tuned water mapping on Sen1Floods11 (water-class IoU); 1-shot 5-way classification on EuroSAT and METER-ML with frozen embeddings, averaged over 200 runs; generation quality on unseen global validation data (MAE, RMSE, SSIM, PSNR, 10 diffusion steps); crop mapping on South Africa Crop Type.

**What is missing for reproduction.** The paper text gives no fine-tuning hyperparameters (epochs, learning rates, augmentation), no train/validation/test splits for the non-PANGAEA experiments, no Dirichlet parameters, no seeds or variance across runs, and the TerraMesh details are deferred to the companion paper. Tables report single numbers without confidence intervals.

## Results

Headline numbers from the paper:

| Setting | Result | Table |
|---|---|---|
| PANGAEA average mIoU, TerraMind v1-B | 58.35 | 6 |
| PANGAEA average mIoU, TerraMind v1-L | 59.57 | 6 |
| PANGAEA average mIoU, CROMA (best other GFM) | 55.29 | 6 |
| PANGAEA average mIoU, task-specific U-Net | 57.58 | 6 |
| Sen1Floods11 water IoU, v1-B, S-1 only / with TiM (S-1 + generated LULC) | 68.00 / 72.25 | 8 |
| Sen1Floods11 water IoU, v1-B, S-2 only / with TiM (S-2 + generated LULC) | 82.26 / 84.75 | 8 |
| Zero-shot water IoU, v1-B | 45.40 | 4 |
| 1-shot 5-way EuroSAT accuracy, v1-B vs Prithvi 2.0 300M | 70.83 vs 61.06 | 5 |

### Fine-tuning on PANGAEA

Against other foundation models the case is clear: v1-B beats every one of them on average mIoU and rank, by 3.06 points over the nearest (CROMA, 55.29), consistent with the paper's "at least 3pp". The paper also stresses that TerraMind is "the only foundation model approach in EO that across the PANGAEA benchmark outperforms task-specific U-Net models" (Section 5.5).

Against the U-Net the margin is 0.77 points (58.35 vs 57.58), and the average hides a split. The per-dataset chart below shows each one. The U-Net leads on six of nine: BurnSr, Sen1Floods11, FBP, DEN, SN7 and AI4Farms. The biggest gap is AI4Farms, 46.34 for the U-Net against 28.12. TerraMind's average is carried by three large wins, MADOS (+14.73), PASTIS (+8.91) and CTM-SS (+8.23).

{% include figure.html src="/assets/img/posts/terramind/terramind-pangaea-unet.svg" caption="Per-dataset PANGAEA mIoU, TerraMind v1-B (frozen encoder) against the task-specific U-Net trained from scratch, sorted by TerraMind's advantage. Chart by us from Table 6 of the paper." alt="Horizontal grouped bar chart over nine datasets. TerraMind v1-B is ahead on MADOS, PASTIS and CTM-SS and behind the U-Net on FBP, Sen1Floods11, SN7, DEN, BurnSr and AI4Farms, where the gap is largest (28.12 against 46.34)." %}

v1-L raises the average to 59.57. The paper says performance "increases by approximately 2pp avg. mIoU for TerraMindv1-L, with a peak of 5pp in multimodal datasets", without naming the baseline. Against v1-B, Table 6 gives +1.22 on average; the best multimodal gain is +2.62 (PASTIS), with +0.16 on Sen1Floods11 and −0.76 on CTM-SS, and the largest gain overall is on the unimodal MADOS (+6.05). Against the U-Net the average gap is +1.99, which would fit "approximately 2pp" (our inference).

Table 7 supports the multimodal claim for v1-B: adding Sentinel-1 to Sentinel-2 raises mIoU from 40.20 to 40.51 on PASTIS, from 89.57 to 90.62 on Sen1Floods11 and from 50.90 to 55.80 on CTM-SS. Only CTM-SS shows a sizeable gain.

Apples to apples: the comparison with other foundation models is like-for-like (frozen encoder, same protocol). The U-Net comparison is not: it is trained from scratch on each task, while TerraMind trains only the head on a frozen encoder.

### Fusion, few-shot and zero-shot

Token-level fusion beat late fusion on Sen1Floods11 in five of seven input combinations (Table 2). The best score is Sentinel-2 plus LULC at 77.04 against 75.65 for late fusion; the two losses are LULC alone (−0.81) and S-1 + LULC (−0.10). The paper reads this as early fusion capturing an internal multimodal representation, particularly when LULC is absent. The late-fusion baseline concatenates embeddings from separate tokenizer encoders under four ConvNeXt blocks; the token-level column is v1-B-single, with model sizes and architectures called comparable. The table does not isolate masked pretraining from other differences.

On few-shot EuroSAT (Table 5), TerraMind beats the other models "by at least 10pp in accuracy"; against Prithvi 2.0 300M the gap in the table is 9.77 points (70.83 vs 61.06), so "about 10 points" is the safer reading. In the supplement (Table 11) v1-B is overall better than v1-L in the few-shot settings (METER-ML with NAIP input has cells where v1-L is higher), which the authors take to mean that model size has limited effect there.

Zero-shot water mapping reaches 45.40 IoU with v1-B, compared with the fine-tuned DeCUR result of 82.17 (Table 4). The paper presents the variant v1-B-single, trained with DynamicWorld LULC, as reaching up to 69.8 and so "up to over 80%" of the state of the art. None of the baselines can be used zero-shot at all.

### Generation and TiM

Generation quality is reported in Table 3. Radar-to-optical gives SSIM 0.750 and PSNR 26.210 (S-1 GRD to S-2 L2A), whereas optical-to-radar gives higher PSNR (28.678) but lower SSIM (0.531), which the paper reads as plausible-looking outputs with weak structural alignment.

TiM results are in Table 8 and shown in the TiM chart below. With S-1 input, water IoU rises from 68.00 to 72.25 (+4.25); with S-2 input it rises from 82.26 to 84.75 (+2.49). In mIoU the gains are 81.06 to 83.65 and 89.70 to 91.14 (+2.59 and +1.44); the paper summarizes this as "up to 2pp mIoU". On crop mapping with South Africa Crop Type (Table 13), TiM moves mIoU from 41.87 to 42.74, under one point.

{% include figure.html src="/assets/img/posts/terramind/terramind-tim-gains.svg" caption="Water IoU on Sen1Floods11 for TerraMind v1-B with and without TiM (generated LULC as extra input). The y-axis starts at 50. Chart by us from Table 8 of the paper." alt="Bar chart of four bars: Sentinel-1 68.00, Sentinel-1 with generated LULC 72.25, Sentinel-2 82.26, Sentinel-2 with generated LULC 84.75." %}

> In the crop-mapping experiment, the authors note that the generated land-cover data "does not include further information on the location and shape" of crops, so it helps only in a general way.
{: .callout}

## Ablations: what drives the gains

The paper has no dedicated ablation section; the evidence is spread across several comparisons, and each leaves something open.

- **Late vs token-level fusion (Table 2).** Supports the benefit of early fusion on one dataset. It does not vary the pretraining objective, so it cannot say that masked correlation learning is the cause.
- **v1-B vs v1-B-single (Section 11.3).** The paper states that v1-B outperforms the single-scale model "for most datasets" and attributes this to "scaling in the data and feature dimension". The two models differ in pixel-level inputs, but v1-B-single was also pretrained on a subset (one million samples, four image modalities). Scale of data and modalities is therefore confounded with the dual-scale design; the paper gives no per-dataset numbers for v1-B-single.
- **Multimodal input (Table 7).** Shows S-1 + S-2 beats either alone on three datasets, with one large gain.
- **TiM (Tables 8, 13).** Compares TerraMind with and without a generated LULC input. What is missing is the control that tells us where the gain comes from: the same input from a non-generative source (for example real or DynamicWorld LULC), or a placebo input of the same size. The paper's own Table 12 gives a hint in a related setting: generated LULC does not surpass DynamicWorld's pseudo-labels (71.98 against 69.87 IoU for v1-B-single), and fine-tuning reaches 76.32.
- **Tokenizer choices (supplement Section 10).** FSQ and VQ reached the same reconstruction level, FSQ with smoother convergence; codebooks above 16K gave artefacts.
- **Not ablated:** the Dirichlet sampling configuration (the authors tried several but report none), the choice of which modalities are pixel-level, and a single-scale model trained on the same data as v1-B.

## Strengths

- **A wide, aligned modality set with a working generation path.** Table 1 and the generation results (Table 3 and the paper's qualitative examples) show a model that does more than classify, and which handles radar, optical, elevation and text in one network.
- **A from-scratch baseline.** Table 6 includes U-Net and ViT rows trained per task, and the paper discusses them rather than leaving them out.
- **Consistent gains against other foundation models.** v1-B leads the average mIoU and rank columns of Table 6, and few-shot EuroSAT is clearly ahead (Table 5, 11).
- **Useful engineering detail on tokenizers.** The supplement documents what failed (high learning rates, codebooks over 16K, EMA).
- **Open release.** Models and code are published, and the paper shows failure cases for generation, not only successes.

## Weaknesses and limitations

**Stated by the authors.**

- Generated results are inferior to fine-tuning a specialized model: "the generation of TerraMind does not surpass the inference results of DynamicWorld" (Section 11.4 and Table 12).
- On large tiles the model "makes assumptions for hidden areas, which are look [sic] accurate for large features like water bodies or the shore line".
- Low-information inputs give artefacts. From a DEM, the model reads dark streams as rivers in the LULC output, and from a geolocation alone, an early error "ripples down across all other modalities as well", yielding consistent but inaccurate generations.
- The tokenizer is sensitive: high learning rates gave NaN losses, low ones blurry output, codebooks over 16K gave artefacts, and EMA made reconstructions look like hallucinations (bridges over rivers vanished).

**Our assessment.**

- Caption quality, for context: the paper's expert review of 1.3k captions found 69% without hallucinations and a mean completeness of 3.87 out of 5.[^6] Part of the pretraining text is therefore synthetic and imperfect.
- The conclusion names multi-temporal, multi-resolution and hyperspectral data as future extensions, so these are not covered.
- The average gain over a U-Net is small (0.77 mIoU) and the U-Net wins six of nine datasets, with a large gap on AI4Farms. The "beats the U-Net" claim is a statement about the average.
- No variance or significance is reported; differences below a point (the crop TiM gain, several Table 2 rows) cannot be separated from noise from the text alone.
- The v1-B versus v1-B-single comparison mixes data scale, modality count and the dual-scale design, so it cannot isolate the contribution of dual-scale input.
- TiM is evaluated on one flood dataset and one crop dataset with a single generated modality, so the "chain-of-thought" analogy is not tested beyond one step.
- The paper's "up to 2pp mIoU" for Table 8 understates the +2.59 for S-1; the gains are still modest in absolute terms.
- Reproduction is hard from the paper alone (see Experimental setup).

## Open questions

1. How much of the TiM gain comes from generation itself rather than from adding any extra input channel? Compare against real LULC, DynamicWorld LULC and a noise placebo.
2. Does chained TiM (two or more generated modalities) help beyond one step, and on tasks other than water and crop mapping?
3. Would a dual-scale model and a token-only model trained on identical data and compute show the same gap as v1-B against v1-B-single?
4. Why does the U-Net win so clearly on AI4Farms, and does unfreezing the encoder change the six datasets lost?
5. How do results vary across seeds? Reporting variance would show which of the sub-point differences are real.

## Takeaways

- TerraMind is a real step towards one model that reads and writes several EO modalities, and it leads other foundation models on PANGAEA.
- Against a task-specific U-Net the evidence is mixed: a 0.77 mIoU average edge, with the U-Net ahead on six of nine datasets.
- Thinking-in-Modalities is an interesting idea, but its measured gains are modest and its source is not yet isolated by controls.

[^1]: Jakubik et al., ["TerraMind: Large-Scale Generative Multimodality for Earth Observation"](https://arxiv.org/abs/2504.11171), ICCV 2025. arXiv v5.
[^2]: Mizrahi et al., ["4M: Massively Multimodal Masked Modeling"](https://arxiv.org/abs/2312.06647), 2023. The TerraMind paper takes its encoder-decoder and masking approach from this work.
[^3]: Blumenstiel et al., ["TerraMesh: A Planetary Mosaic of Multimodal Earth Observation Data"](https://arxiv.org/abs/2504.11172). The dataset is described in the paper's supplement, Section 8.
[^4]: Mentzer et al., ["Finite Scalar Quantization: VQ-VAE Made Simple"](https://arxiv.org/abs/2309.15505), 2023.
[^5]: PANGAEA is the benchmark of Marsocci et al. (cited as reference 50 in the paper). The TerraMind paper mentions an UperNet head and frozen encoders, but defers the rest of the protocol to it.
[^6]: The 69% figure is the share of captions without any hallucination, so we infer that roughly 31% contained some; the paper does not state that number. The captions come from the TerraMesh pipeline with LLaVA-Next and Overture Maps tags.
