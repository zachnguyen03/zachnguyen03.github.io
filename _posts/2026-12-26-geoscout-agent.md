---
title: "GeoScout-Agent: Giving Earth Observation VLMs a Second Look"
description: "A tool-using agent loop with zoom, SAM3 and DINOv3 on top of GPT-5-mini, tested on GeoBench-VLM."
category: reviews
tags: [remote-sensing, agents]
tldr: "GeoScout-Agent wraps a vision-language model in a short tool loop (zoom, sharpen, SAM3, DINOv3, code) and raises GeoBench-VLM accuracy from 0.520 to 0.610 for GPT-5-mini, mostly on counting. The gains are real but the ablations are single-run and some reported numbers do not line up."
paper:
  title: "When Vision Needs a Second Look: Tool-Augmented Iterative Perception for Earth Observation"
  authors: "Dev, Garg et al."
  venue: "TMLR 2026"
  arxiv: "https://arxiv.org/abs/2612.24920"
---

## The paper at a glance

Vision-language models (VLMs) answer questions about satellite images in one forward pass: image in, answer out. GeoScout-Agent, from IIT Roorkee and published in Transactions on Machine Learning Research (TMLR, 08/2026), replaces that single pass with a loop. A base VLM (GPT-5-mini, or Qwen3-VL-30B-A3B-Instruct in a second set of experiments) can call five image tools, see their outputs, and decide whether to call more before answering: a zoom, an unsharp-mask sharpener, SAM3 text-prompted segmentation, DINOv3-based class-agnostic box discovery, and Python code execution. Nothing is trained. The contribution is the system design and a fairly thorough evaluation on GeoBench-VLM, a benchmark of geospatial multiple-choice and grounding tasks.[^1]

The headline result is that GPT-5-mini goes from 0.520 to 0.610 average accuracy over 17 single-image tasks, which the abstract reports as "a relative 17.3% improvement". Most of the gain is in object counting.

The authors list three contributions (Section 1):

1. GeoScout-Agent, "an agentic framework for Earth observation that transforms geospatial reasoning from single-pass VLM inference into an iterative tool-augmented reasoning framework".
2. The integration of several vision and analysis tools "as controllable subroutines within a language-driven agent", enabling multiscale inspection, segmentation-assisted counting and iterative refinement.
3. Consistent improvements over the corresponding tool-free baseline, "particularly for dense object counting and spatial reasoning tasks".

## Background and problem setting

**The benchmark.** GeoBench-VLM evaluates VLMs on remote sensing tasks phrased mostly as five-option multiple-choice questions (MCQ): scene and land-use classification, aircraft and ship type classification, disaster and fire-risk assessment, and eight counting tasks (buildings, trees, water bodies, vehicles, aircraft, marine debris). It also has a referring expression detection task (output a bounding box for "1 baseball-diamond at the bottom"), temporal tasks with image pairs or sequences, captioning, and a referring segmentation task that this paper excludes because its text-only interface cannot output masks. The paper's introduction notes that even strong VLMs such as LLaVA-OneVision "plateau at roughly 41% accuracy" on this benchmark, with systematic failures on counting and fine-grained categories.

**The gap.** The paper's diagnosis is that single-pass inference cannot adapt: a model that sees one fixed-resolution image cannot zoom into a parking lot, re-check a cluster of rooftops or correct an early miscount. Prior EO agents mostly route queries to external models or retrieval. RS-Agent is named as "the closest conceptual precursor", but its emphasis is on knowledge retrieval and decision routing rather than visual grounding. ZoomEarth zooms only when a low-confidence criterion fires; ZoomSearch relies mainly on retrieval; Earth-Agent's released implementation is tailored to its own benchmark.[^2] The claimed gap is a general-purpose loop in which perception models are called repeatedly on the raw image and their visual outputs go back to the VLM.

**Terms used later.**
- *ReAct*: the reason-then-act prompting pattern in which a language model alternates between a thought, a tool call and an observation.[^3] GeoScout-Agent follows this pattern.
- *SAM3*: a segmentation model that returns instance masks for a text prompt ("cars"). *DINOv3*: a self-supervised vision Transformer; here its patch features are clustered with K-means to produce candidate boxes without class labels.[^4]
- *LangGraph*: the graph-execution layer of LangChain, used to implement the loop as a cycle between an agent node and a tool node.
- *Accuracy* for MCQ tasks is the share of correct options; *Prec@0.5* for referring detection is the share of predicted boxes with intersection-over-union (IoU) of at least 0.5 against the ground truth; *MAE* is the mean absolute error of an integer count.
- *pp* means percentage points.

## Method

### Overview

The system is a directed graph with two nodes (Section 3.1, Appendix C.2). The *reasoning node* is the VLM; it reads the whole conversation so far and either emits tool calls or a final answer. The *execution node* runs the requested tools and appends their outputs, including new images such as crops or mask overlays, to the conversation. The paper's Fig. 1 shows the loop.

{% include figure.html src="/assets/img/posts/geoscout-agent/geoscout-framework.png" caption="GeoScout-Agent overview: a GeoBench-VLM question and image go to GPT-5-mini, a parser dispatches tool calls (zoom, DINOv3, code, SAM3, sharpen), and the resulting observation is fed back until a final response is produced. Figure 1 from Dev et al. (2026), CC BY 4.0." alt="Diagram: a satellite image with the question 'How many vehicles are visible in this image?' and five options enters a green box labelled GeoScout-Agent. Inside, GPT-5-mini feeds a parser, which calls a tool panel with Zoom, DINOv3, Code, SAM3 and sharpen; the output image with coloured vehicle masks loops back to GPT-5-mini. An arrow leaves the loop to 'OUTPUT: D'." %}

### State: an ordered message list

The state, called AgentState, is "an ordered message list that persistently accumulates all user inputs, agent actions, and tool outputs" (Section 3.1). The design reason is that later steps can condition on all earlier evidence rather than only the latest observation. Nothing is summarised or dropped, so context grows with every tool call; the paper reports the cost of this in Section 4.2 (see Results).

The paper writes no equations for the loop. In our own notation, with $$s_0$$ the question and image and $$\pi$$ the VLM, one step is

$$a_t = \pi(s_t), \qquad s_{t+1} = s_t \oplus a_t \oplus \text{tool}(a_t),$$

where $$a_t$$ is either a set of tool calls or a final answer, $$\oplus$$ appends to the message list, and $$\text{tool}(a_t)$$ is the text and image output of the executed tools. The loop stops when $$a_t$$ is a final answer or one of the stopping rules below fires.

### The VLM controller

GPT-5-mini (accessed through Microsoft Azure AI Foundry) is the orchestrator in the main experiments, with temperature 0.3 throughout. Qwen3-VL-30B-A3B-Instruct, served locally through Ollama on one RTX A6000, is the second controller (Section 4.3, Appendix C.1). The controller is steered only by a system prompt (Appendix E.2), which describes each tool, when to use it, and a budget: "you have a maximum of 3 tool calls, so choose wisely". The prompt also contains direct hints such as "For counting tasks, use sam3 or DINOv3". This matters for interpreting the ablations later: the "tool-selection policy" is the prompted behaviour of an off-the-shelf model, not something trained.

### The tools

All five tools are listed in Section 3.3, with code and parameters in Appendices C and D.

- **Zoom.** Crops a region around agent-chosen normalised coordinates $$(x, y) \in [0, 1]^2$$ with a default zoom factor of 2.0 and resizes it to 448 × 448 pixels with Lanczos interpolation. The VLM chooses where to look.
- **Sharpen.** A Pillow unsharp mask with radius 2 and threshold 3; intensity defaults to 2.0 and the agent may set it between 1.0 and 3.0. Intended for hazy or blurred imagery.
- **SAM3.** Given a text prompt, returns an image with coloured instance masks (threshold 0.5). In the paper's words it enables "object counting, region isolation, and pixel-level analysis".
- **DINOv3.** Uses the satellite-pretrained ViT-L/16 checkpoint. Patch features are L2-normalised and clustered with K-means into $$K = 4$$ groups; the largest cluster is assumed to be background, and the other three become masks, contours and bounding boxes. The reason given is exploratory analysis "when object categories are unknown".
- **Code execution.** Runs Python (PIL, NumPy, OpenCV) on the image, for pixel statistics, geometric transforms or custom filters.

A web search tool also exists, but the paper states that it "was not invoked on any GeoBench-VLM evaluation sample", so all reported results are without retrieval.

### Stopping rules

The loop ends (Section 3.4) when the model answers without requesting tools, when the maximum number of tool calls is reached (3 in all experiments), or when an empty response is detected. In the last two cases the VLM is called once more without tool bindings to force a textual answer. A LangGraph recursion limit of 20 is an extra guard. Appendix C.1 says a larger tool budget or recursion limit "increased inference latency without yielding meaningful performance improvements", but no numbers are given for that.

### How counts become answers

For the count-error analysis, "the agent first predicts an integer count, which is then mapped to the nearest multiple-choice option" (Section 4.1). This lets the paper report MAE alongside accuracy. The standalone tool diagnostics in Appendix B.2 use the same nearest-option mapping, with random tie-breaking.

The paper's Fig. 3 shows a full trace on a vehicle-counting question: DINOv3 proposes boxes, SAM3 segments vehicles, a zoom separates a tight cluster, and the agent selects the correct option. Fig. 2 shows the base model, without tools, on the same image and question, writing a confident step-by-step count that sums to the wrong option.

{% include figure.html src="/assets/img/posts/geoscout-agent/geoscout-vehicle-trace.png" caption="A successful GeoScout-Agent trace on vehicle counting: four thoughts and three tool calls (DINOv3, SAM3, zoom) before the final answer. Figure 3 from Dev et al. (2026), CC BY 4.0." alt="Panel showing an aerial image of a long building beside parking areas. Thought 1 plans object discovery; Tool 1 DINOv3 draws pink and green boxes; Thought 2 notes overlapping regions and calls Tool 2 SAM3, which colours individual vehicles; Thought 3 asks for a closer look and Tool 3 Zoom shows four white cars and a van; Thought 4 combines the evidence and outputs D, marked correct." %}

## Experimental setup

**Benchmark subsets.** Four of GeoBench-VLM's five task categories: single-image MCQ (17 tasks), temporal reasoning (5 tasks), referring expression detection and captioning. Table 7 counts 3,994 single-image samples for the Qwen3 runs (2,940 classification, 1,054 counting). Images are used as provided; GeoBench-VLM has already converted multispectral and SAR inputs to RGB (Section 7).

**Baselines.** The main comparison is each base model with and without the loop: GPT-5-mini vs GeoScout-GPT5mini, and Qwen3-VL vs GeoScout-Qwen3. Thirteen other VLMs (GPT-4o, EarthDial, Qwen2-VL, LLaVA-OneVision, SkySenseGPT, GeoChat and others) appear in Tables 1–3 and Fig. 4. Section 4.5 adds three agentic systems, Earth-Agent, ZoomEarth and ZoomSearch, on an 850-sample subset (50 samples per task × 17 tasks). Earth-Agent and ZoomSearch use the same Qwen3-VL backbone as GeoScout-Qwen3; ZoomEarth uses its released 3B checkpoint.

**Diagnostics.** A passive high-resolution baseline (GPT-5-mini on 4× Lanczos-upsampled images, no tools), standalone evaluations of SAM3, DINOv3 and code execution, three fixed counting strategies (2×2 grid crops, 3×3 tiles, median of three passes), a leave-one-out ablation over seven components, and four repeated runs of GeoScout-Qwen3.

**Metrics.** Accuracy for MCQ, BERTScore for captions, Prec@0.5 and Prec@0.25 for referring detection, MAE for counts.

**Hardware.** Two NVIDIA RTX A6000 GPUs (one for the local Qwen3 model, one for SAM3 and DINOv3). All hyperparameters are in Table 13.

**What is missing for reproduction.** No code repository is linked from the paper or project page. GPT-5-mini is a hosted model whose behaviour can change. The GPT-5-mini results are single runs; only GeoScout-Qwen3 has repeated runs. The ablation's "learned-policy" and "iter-refine" removals are not defined operationally (what replaces the policy, and what a non-iterative agent does with three tools), and the baseline's exact count-elicitation procedure for MAE is not described.

## Results

Headline numbers:

| Setting | Tool-free | GeoScout | Source |
|---|---|---|---|
| GPT-5-mini, overall accuracy (17 single-image tasks) | 0.520 | 0.610 | Table 11 |
| Qwen3-VL, overall accuracy (%) | 41.2 | 55.4 ± 1.4 | Table 5 |
| GPT-5-mini, counting accuracy | 0.3971 | 0.5261 | Table 1 |
| GPT-5-mini, object classification | 0.6613 | 0.7330 | Table 1 |
| GPT-5-mini, referring detection Prec@0.5 | 0.0491 | 0.0756 | Table 2 |
| Qwen3-VL, counting MAE | 3.1 | 1.55 | Table 12 |
| Agentic baselines, overall accuracy (%), 850 samples | ZoomSearch 42.6 | 55.4 | Table 4 |

### Where the gains are

Counting is where the loop pays off. For GPT-5-mini, building counting rises by 17.6 pp, tree counting by 31.8 pp and water-body counting by 25.9 pp (Section 4.1). In relative terms the tree count more than doubles (+122.78%), but from a low base of 0.259. With Qwen3, general aircraft counting goes from 32.3% to 61.9% and specific vehicle counting from 27.7% to 55.8% (Table 5). The density analysis (Fig. 5 of the paper) shows GeoScout-GPT5mini above GPT-5-mini in every object-count bin and above every plotted baseline from 5–10 objects upward, with the largest gains for medium and high densities. In the sparsest bin (≤5 objects) it is not the best model: LLaVA-OneVision and several other baselines plot higher. The chart below shows every task for GPT-5-mini, together with the passive high-resolution baseline.

{% include figure.html src="/assets/img/posts/geoscout-agent/geoscout-highres-ablation.svg" caption="Per-task GeoBench-VLM accuracy for GPT-5-mini in a single pass, GPT-5-mini on 4× upsampled images, and GeoScout-GPT5mini, sorted by GeoScout's gain over the single pass. Chart by us from Table 11 of the paper." alt="Horizontal grouped bar chart over 17 tasks plus overall. GeoScout-GPT5mini is highest on every task. The largest gains are trees counting (0.259 to 0.577), water bodies counting (0.329 to 0.588) and general vehicle counting (0.280 to 0.500); the smallest are scene classification (0.872 to 0.899) and disaster classification (0.590 to 0.617). Overall: 0.520, 0.521 and 0.610." %}

Classification gains are smaller and closer to the noise floor. Scene understanding moves from 0.7294 to 0.7728 (Table 1); the paper says GeoScout-GPT5mini outperforms "all single-pass VLMs on this category", which holds, but EarthDial is at 0.7705, only 0.0023 behind. On event detection EarthDial (0.5418) stays ahead of GeoScout-GPT5mini (0.4901). Captioning barely moves (0.8533 to 0.8555 BERTScore), which the authors attribute to captioning emphasising "holistic semantic description rather than fine-grained verification".

### Where it does not help much

Referring expression detection remains weak. GeoScout raises GPT-5-mini's Prec@0.5 from 0.0491 to 0.0756, while Sphinx reaches 0.3408 and EarthDial 0.2429 (Table 2). The object-size breakdown in Fig. 7 of the paper shows only marginal gains, and the authors conclude that failures "primarily arise from representational and grounding limitations rather than insufficient visual resolution". In other words, zooming does not teach a model to output accurate coordinates.

Temporal tasks improve on all five columns of Table 3, but two absolute numbers deserve attention. On temporal crop classification GPT-5-mini scores 0.0909 and GeoScout 0.1636. If these questions have five options, as the prompts suggest, both are below the 20% a random guess would give (our inference). On damaged-building counting GeoScout (0.4459) remains below GPT-4o (0.5667). GeoScout is the best model in Table 3 only on disaster classification, farm-pond change detection and land-use classification.

On the Qwen3 side, the paper is careful about crop type classification: 23.6 ± 5.8% is "close to the 20% chance level for this five-class task", and the authors explicitly "do not claim an established improvement for this task" (Section 4.3).

### Cost

GeoScout-GPT5mini takes 4.30 s per sample against 0.90 s without tools, and 1,884 tokens per interaction against 779, a 2.42× increase (Section 4.2). It calls 2.79 tools per sample on average, against a cap of 3 tool calls, so for GPT-5-mini the budget is used up on most samples (our inference). The usage rates are SAM3 86%, zoom 64%, DINOv3 18%, sharpening 12% and code 9%. The paper reads 2.79 calls as "selective rather than exhaustive tool usage"; with a cap of 3 we would read it as close to exhaustive. GeoScout-Qwen3 is more frugal at 2.01 calls (Table 7), but it still calls at least one tool on 83.8% of samples. The authors frame the system as suited to "analyst-in-the-loop and other accuracy-sensitive Earth observation pipelines", not bulk inference.

### Apples to apples

The with/without-tools comparison is the clean one: same model, same temperature, same samples. Two caveats apply. First, the agent and the baseline use different prompts (Appendix E.1 vs E.2), and the agent prompt includes task hints ("For counting tasks, use sam3 or DINOv3"), so part of the gain could be prompt-driven. Second, the other 13 VLMs appear to come from the GeoBench-VLM suite (Section 4.1 says four additional models were evaluated beyond it) and run without tools; the fair comparison against those models would give them the same tools.

The agentic-baseline comparison (Table 4) is useful but uneven. Earth-Agent's released code targets a different benchmark, and ZoomEarth's zoom was activated on only 48 of the 850 samples, as the paper notes. Two numbers also do not line up. The text says GeoScout-Qwen3 beats ZoomSearch "by 12.5 percentage points", but Table 4 gives 55.4 against 42.6, a gap of 12.8. And the 55.4 on the 850-sample subset is identical to the full-benchmark mean in Table 5. The paper does not say whether the subset score was computed separately or copied from the full run.

## Ablations: what drives the gains

The paper runs several controls, and the best of them are good.

- **More pixels alone do nothing on average (Table 11).** Feeding GPT-5-mini 4× upsampled images moves overall accuracy from 0.520 to 0.521, while GeoScout reaches 0.610. The per-task picture is noisier than the average suggests: upsampling helps general vehicle counting (0.280 to 0.353) and trees counting (0.259 to 0.318) but hurts marine debris counting (0.350 to 0.260) and fire risk (0.208 to 0.158). The gains and losses cancel out. The control is still the right one, and GeoScout beats the high-resolution input on every task.
- **Fixed decompositions are worse than doing nothing (Table 12).** On 1,054 counting questions with Qwen3, 3×3 tiling reaches 14.5% accuracy, 2×2 grid crops 19.1% and a median of three passes 22.9%, all below the tool-free single pass at 37.4%. GeoScout-Qwen3 reaches 53.8% with MAE 1.55. The chart below shows the comparison. The paper explains the tiling failure by boundary-straddling objects, which is plausible, though the size of the drop (and MAE rising from 3.1 to over 8) suggests, in our reading, that per-tile summing also accumulates errors.

{% include figure.html src="/assets/img/posts/geoscout-agent/geoscout-counting-baselines.svg" caption="Counting accuracy and mean absolute error of fixed strategies, the tool-free single pass and GeoScout-Qwen3 on 1,054 GeoBench-VLM counting questions. Chart by us from Table 12 of the paper." alt="Two horizontal bar charts. Left, MCQ accuracy: tiling 14.5, grid-crop 19.1, multi-pass 22.9, tool-free 37.4, GeoScout-Qwen3 53.8. Right, MAE: tiling 8.7, grid-crop 8.2, multi-pass 9.2, tool-free 3.1, GeoScout-Qwen3 1.55." %}

- **Tools alone are weak (Appendix B.2).** SAM3 used as a counter by itself gets 29.32% (Table 8), generated counting code 7.97% (Table 10), and DINOv3 boxes a mean IoU of 8.5% with Prec@0.5 of 4.37% (Table 9). So the agent is not simply passing through a strong tool's answer; the VLM's judgement over tool outputs matters.
- **Leave-one-out (Table 6).** Seven components are removed one at a time from GeoScout-Qwen3. Over all 17 tasks, removing iterative refinement costs 3.5 pp and removing the "learned" tool-selection policy 3.3 pp; on counting, the policy removal costs 6.8 pp and zoom removal 3.0 pp. Removing SAM3 *raises* the classification macro average by 4.5 pp, and the overall average by 2.0 pp. The appendix explains one of these cells, crop type (+8.6 pp), with task–tool mismatch: SAM3 masks encode geometry rather than the spectral or texture cues needed for crop type, and they can partly hide the image.

What these ablations do not establish:

- **Each ablation is a single run.** The full agent is averaged over four runs, but every leave-one-out configuration is run once at temperature 0.3 (Appendix B.1.1). The paper greys out cells with $$\lvert\Delta\rvert < 2\sigma$$, where $$\Delta = \text{ablated} - \text{full}$$ and $$\sigma$$ is the per-task standard deviation from Table 5. This is a sensible filter, but $$\sigma$$ describes the full agent's variance, not that of the single ablated run.
- **The main text and appendix disagree on one cell.** Section 5 says "removing DINOv3 improves Aircraft Type Classification accuracy by 10.0 pp". Appendix B.1.1 says that DINOv3 was invoked on only 4.4% of those samples, so removing it "cannot mechanistically move accuracy by ±10–14 pp", and attributes the shift to temperature-induced flips. The appendix reading is the more credible one, and it is also a warning about every other large single-run cell.
- **"Learned policy" and "iterative refinement" are undefined interventions.** Nothing in the system is trained, and the paper does not say what replaces the policy when it is removed (random tools? fixed order?) or how three tools are used without iteration. Without that, the two largest effects in the table are hard to interpret.
- **The ablations are on Qwen3 only.** The headline GPT-5-mini system has no component ablation.

## Strengths

- **The right controls for the obvious objections.** The high-resolution baseline (Table 11) and the fixed tiling and multi-pass baselines (Table 12) directly address "it is just more pixels" and "it is just more passes", and both objections fail.
- **A clear, cheap gain on counting.** Counting improves by 12.9 points of accuracy for GPT-5-mini (Table 1), and count MAE halves for Qwen3 (3.13 to 1.55, Section 4.1). No model is trained, and the loop costs a few seconds per image.
- **The paper reports where it fails and says so.** Referring detection, crop classification and captioning are reported as weak or unchanged, and the authors decline to claim the Qwen3 crop result because it is within variance.
- **The behaviour is inspectable.** Per-task tool invocation rates (Table 7), standalone tool diagnostics, full prompts (Appendix E) and tool code (Appendix D) make it clear what the agent actually does, for instance that it rarely abstains from tools.[^5]
- **It transfers across controllers.** The loop helps both a hosted model and an open model, with a larger relative gain for the weaker one (41.2 to 55.4 for Qwen3 is +34.5% relative, our computation from Table 5).

## Weaknesses and limitations

**Stated by the authors.**

- Only the evaluated VLMs are tested; "substantially larger open-source or proprietary frontier models" are not (Section 7).
- Repeated runs are reported only for GeoScout-Qwen3; "exhaustive multi-run evaluations across all models and ablation settings were beyond the scope of this study" (Section 7).
- GeoBench-VLM converts multispectral and SAR imagery to RGB, so the system never sees native multispectral or radar data (Section 7).
- The controller "rarely abstains from tool use entirely" (any tool on 98.8% of counting and 78.4% of classification samples, Table 7), and unnecessary masks or overlays may obscure fine-grained cues (Appendix B.1.2).
- Temporal reasoning and fine-grained grounding remain weak (Sections 4.1 and 6).

**Our assessment.**

- **Single-run GPT-5-mini numbers.** The headline 0.520 → 0.610 has no variance estimate. The Qwen3 runs show σ up to 5.8 pp on single tasks (Table 5), so the smaller GPT-5-mini task gains (scene classification +0.027, disaster classification +0.027) are not established.
- **Prompt confound.** The baseline and agent prompts differ, and the agent prompt contains per-task tool hints. A baseline with the same system prompt and the tools disabled would isolate the loop.
- **Internal inconsistencies.** The ZoomSearch margin (12.5 in the text vs 12.8 from Table 4), the DINOv3 ablation cell, and the identical 55.4 on the subset and the full set should have been caught in review. None changes the overall conclusion, but they lower confidence in the smaller numbers.
- **"Learned" is a misnomer.** The tool-selection policy is the base model following a prompt. Calling it learned suggests a training step that does not exist.
- **Comparisons to other VLMs are not tool-matched.** The 13 single-pass models are not given the same tools, so the heatmap mostly shows what GPT-5-mini plus tools can do, not that the loop beats other model designs.
- **No released code.** The paper and project page link no repository, which matters for a systems paper whose behaviour depends on prompts, tool wrappers and a hosted model.

## Open questions

1. How much of the gain survives if the baseline gets the agent's system prompt, task hints included, with tools disabled?
2. What do the GPT-5-mini results look like over several runs, and which per-task gains exceed run-to-run variance?
3. Would a router that lets the agent skip SAM3 on classification tasks recover the +4.5 pp that removing SAM3 gives on the classification macro average (Table 6)?
4. Does the loop help on native multispectral or SAR inputs once the tools (and the VLM) can read them, or is it specific to RGB counting?
5. With a larger tool budget than 3, do counting gains continue on the densest scenes (more than 50 objects), where one zoom covers only a fraction of the image?

## Takeaways

- A short tool loop around an off-the-shelf VLM gives large, well-controlled gains on satellite-image counting, and the high-resolution and tiling controls rule out the simplest explanations.
- Classification, grounding and captioning gain little, and removing SAM3 actually helps classification: tool use should be routed by task, not applied everywhere.
- Treat the component ablations and the smaller per-task gains as provisional: they are single runs, two are undefined interventions, and a few numbers in the text do not match the tables.

[^1]: Danish et al., "GeoBench-VLM: Benchmarking Vision-Language Models for Geospatial Tasks", ICCV 2025 (as cited in the paper).
[^2]: Liu et al., ["ZoomEarth: Active Perception for Ultra-High-Resolution Geospatial Vision-Language Tasks"](https://arxiv.org/abs/2511.12267), 2025; Zhou et al., ["Look Where It Matters: Training-Free Ultra-HR Remote Sensing VQA via Adaptive Zoom Search"](https://arxiv.org/abs/2511.20460), 2025; Feng et al., ["Earth-Agent: Unlocking the Full Landscape of Earth Observation with Agents"](https://arxiv.org/abs/2509.23141).
[^3]: Yao et al., ["ReAct: Synergizing Reasoning and Acting in Language Models"](https://arxiv.org/abs/2210.03629), 2023.
[^4]: Carion et al., ["SAM 3: Segment Anything with Concepts"](https://arxiv.org/abs/2511.16719), 2025; Siméoni et al., ["DINOv3"](https://arxiv.org/abs/2508.10104), 2025. The DINOv3 checkpoint used is the satellite-pretrained ViT-L/16 (SAT-493M).
[^5]: For future evaluation the authors point to agentic benchmarks that score intermediate steps, such as tool-selection accuracy, including Shabbir et al., ["ThinkGeo: Evaluating Tool-Augmented Agents for Remote Sensing Tasks"](https://arxiv.org/abs/2505.23752), 2025 (Section 8).
