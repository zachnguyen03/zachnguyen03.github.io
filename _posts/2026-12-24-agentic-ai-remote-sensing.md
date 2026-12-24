---
title: "Agentic AI for Remote Sensing: When Workflows Fail Silently"
description: "A position paper argues Earth observation breaks the assumptions behind generic LLM agents."
category: reviews
tags: [remote-sensing, agents]
tldr: "Earth observation workflows are stateful, order-dependent and partly irreversible, so generic agent assumptions fail and errors pass silently. The paper proposes a verifier-guided, geospatial-state-aware design and new trajectory-level metrics, without testing them."
paper:
  title: "Agentic AI for Remote Sensing: Technical Challenges and Research Directions"
  authors: "Munir et al."
  venue: "arXiv 2026 (position paper)"
  arxiv: "https://arxiv.org/abs/2604.24919"
---

## The paper at a glance

This is a position paper from MBZUAI, TU Munich and BIFOLD / TU Berlin (arXiv comment: "31 pages. Position Paper"). It contains arguments, a conceptual blueprint and proposed metrics, but no experiments.[^1] Its thesis is that Earth observation (EO) is moving from static prediction toward multi-step analytical workflows, and that "EO is not a straightforward extension of generic agentic AI." The authors call the resulting problems structural rather than incidental: operations such as reprojection, resampling and compositing change the data that later steps must reason over, so errors can propagate silently.

The paper states three contributions (Section 1.3):

1. **Positioning EO as a distinct agentic domain.** It makes explicit the assumptions generic tool-using agents rely on and explains why they become fragile in EO.
2. **Identifying EO-specific failure modes.** It analyzes how those assumptions break in geospatial pipelines: invalid tool ordering, spatial or temporal misalignment, silent propagation of preprocessing errors, and plausible outputs that violate geospatial or physical validity.
3. **Deriving EO-native design and evaluation principles.** These are structured geospatial state, state-transforming scientific tools, verifier-guided reasoning, validity-aligned learning objectives, and trajectory-level evaluation beyond final-answer accuracy.

The scope is deliberate. The authors say the paper "does not introduce a new benchmark, propose a single agent architecture, or attempt a conventional survey of the agentic AI literature," and that its formulations are "conceptual design patterns for EO-native agentic models rather than as a single prescribed implementation" (Sections 1.3 and 5). The question is therefore whether the argument is sound and the proposals testable.

## Background and problem setting

**What came before.** The introduction traces four stages (its Fig. 1): task-specific predictive models (land-cover classification, detection, segmentation, change detection), EO foundation models that learn transferable representations from unlabeled data, EO vision-language models that add captioning, VQA and conversation over imagery, and, most recently, agentic models. The paper's judgement on the first three is that each stays on the side of prediction: fixed inputs and outputs, representation learning, or "input-output prediction rather than sequential, tool-grounded reasoning over geospatial state."

**Agents in general.** An agentic model, in the paper's usage, does not emit one prediction. It operates over trajectories of actions and observations: it decomposes a goal, selects tools, executes intermediate steps and uses their outputs to guide the next. Section 2.1 lists the recurring patterns: tool-augmented (vision-)language models, planner-executor-verifier pipelines, and supervised fine-tuning over multi-step trajectories sometimes followed by reinforcement learning.

**The gap.** First-wave EO agents exist (the paper names RS-Agent, MapAgent, ThinkGeo, OpenEarthAgent, Earth-Agent, REMSA and others), and two recent surveys already cover the area.[^2] The paper's claim is narrower than a survey: generic agent frameworks are built for settings where tools behave like predictable functions and mistakes are recoverable, and EO violates those settings.

**Terms we need later.**

- *CRS*: coordinate reference system, the frame in which coordinates are expressed.
- *GSD*: ground sampling distance, the ground size of one pixel.
- *Trajectory*: the sequence of states and tool actions an agent produces.
- *Verifier*: a component that checks whether an intermediate step is valid, as opposed to whether the final answer looks right.

### A concrete example

Fig. 2 of the paper is its running example: estimate the newly flooded area inside an area of interest after an August 2024 flood, from pre- and post-event imagery. A generic agent trace ends at 23.8 km² and an EO-native trace at 8.6 km². The generic trace fails four ways: a temporal-window mismatch (pre-event scene dated 2024-01-05 against a post-event scene of 2024-08-20), a wrong transformation order (resampling a 30 m mask to 10 m before alignment), a CRS mismatch (an EPSG:4326 raster against an EPSG:32643 AOI), and a unit-conversion error (wrong cell area after reprojection). The EO-native trace matches the event window, reprojects everything first, resamples once to a shared grid and takes cell area from metadata.

{% include figure.html src="/assets/img/posts/agentic-ai-remote-sensing/fig2-traces.png" caption="Generic versus EO-native agent traces for a flood-area estimate. Both traces look fluent; only the second keeps the intermediate states valid. The numbers are illustrative, not from a measured run. Figure developed with the help of ChatGPT, per the paper's caption. Figure 2 from Munir et al. (2026), CC BY 4.0." alt="Two columns of four numbered agent steps for estimating flooded area. Left, the generic trace, shows four red warnings (wrong temporal window, wrong transformation order, CRS mismatch, unit conversion error) and ends at 23.8 square kilometres. Right, the EO-native trace shows four green checks and ends at 8.6 square kilometres. Satellite thumbnails of the area before and after flooding sit at the top." %}

We read this figure as an illustration, not as evidence: the paper does not say these traces came from a real agent, and the numbers (23.8 versus 8.6 km²) show only what the failure modes could do to a result.

### The five implicit assumptions

Section 2.2 names five assumptions that "are often reasonable in domains such as web interaction, code execution, or simulated environments, but they are rarely stated explicitly." Fig. 3 of the paper pairs each with why it usually holds and how EO breaks it.

1. **Tools behave independently.** Tools are modeled as largely independent functions whose effects depend primarily on current inputs rather than accumulated workflow state. EO counterpart: geospatial tools are stateful (reprojecting alters pixel meaning).
2. **Actions are reversible.** Bad actions are treated as recoverable, so agents can retry. EO counterpart: transformations such as resampling are partly irreversible.
3. **The environment exposes correctness.** Feedback is assumed to be enough to judge an action. EO counterpart: spatial misalignment can stay hidden (a wrong CRS yields an invalid flood map without an error).
4. **Errors are locally detectable.** Mistakes are assumed to appear near the step that caused them. EO counterpart: errors propagate across the pipeline (NDVI computed before correction).
5. **Internal evaluation is sufficient.** Logical consistency, task-completion signals, learned evaluators or reward proxies are assumed to track quality. EO counterpart: validity needs external grounding (geo-validity is not task success).

{% include figure.html src="/assets/img/posts/agentic-ai-remote-sensing/fig3-assumptions.png" caption="The five assumptions read left to right: what generic agents assume, why that often holds, how EO breaks it, and an EO example. Drawings from ChatGPT, per the paper's caption. Figure 3 from Munir et al. (2026), CC BY 4.0." alt="Four-column table graphic titled Implicit Assumptions of Agentic AI vs Earth Observation Realities. Columns: Generic Agentic Assumptions, Why They Often Hold, EO Settings/Constraints, EO Use Case Example. Five rows, from Tools behave independently down to Internal evaluation sufficient, each linked by arrows to its counterpart." %}

Section 3 supplies the domain reasons: spatial scale, resolution and coverage; object ambiguity and context dependence (flooded regions or burned areas are defined by comparison across time, not by a single image); multi-modal, physics-driven measurements; temporal reasoning that goes beyond sequential modeling (irregular sampling, clouds, seasonality); and physical constraints, geospatial validity and risk. We think the common thread, and the premise the rest of the paper needs, is that validity is external: it lives in geometry, time, physics and provenance, not in the agent's own transcript.

## The proposed framework

Everything in this section is proposal, not result. The paper says its formulations are conceptual, and Section 5 builds them in data-flow order: state, feasible actions, the optimization problem, learned tools, training, and the planner-executor-verifier decomposition.

The central definition (Section 1.1) is the paper's compact summary:

> "An EO agent is a geospatial state updater."
{: .callout}

It selects parameterized tools, modifies structured EO state, and must preserve geospatial and physical validity across intermediate transitions.

### State, actions and transitions

At step $$t$$ the full state holds the data representation $$x_t$$ (tile, raster, mask, vector output or derived product), the CRS $$c_t$$, spatial resolution or GSD $$r_t$$, spatial extent $$e_t$$, temporal window $$\tau_t$$, sensing modality $$m_t$$, an uncertainty or reliability descriptor $$u_t$$, provenance $$p_t$$ (how the state was produced) and tool history $$h_t$$. For the formulas that follow, the paper drops the last two and treats them as auxiliary metadata (Eq. 1):

$$s_t = (x_t, c_t, r_t, e_t, \tau_t, m_t, u_t).$$

An action is a parameterized tool call $$a_t=(\kappa_t,\theta_t)$$, with $$\kappa_t$$ the tool and $$\theta_t$$ its arguments. Executing it induces a transition (Eq. 2)

$$s_{t+1} \sim \mathcal{T}(\cdot \mid s_t, a_t),$$

where $$\mathcal{T}$$ is the transition model. The paper says it can contain deterministic updates (clipping, reprojection, metadata changes) and stochastic ones (cloud-masking ambiguity, interpolation artifacts, sensor noise, learned-model uncertainty). The motivation is that each tool call changes the context all later steps work in: reprojection changes the reference frame, resampling changes effective resolution, clipping changes spatial support. The paper contrasts this with agentic pipelines that "reduce intermediate analytical states to unstructured text" (Section 5.2).

### Feasibility: which actions are admissible

The paper separates structural feasibility (is this call admissible at all?) from methodological quality (how well does a feasible call preserve validity?). Feasibility restricts the action set (Eq. 3):

$$\mathcal{A}_{\mathrm{feas}}(s_t) = \{a\in\mathcal{A} : g_{\mathrm{feas}}(s_t,a)=1\},$$

where $$\mathcal{A}$$ is all possible tool invocations and $$g_{\mathrm{feas}}$$ is a hard predicate. One possible factorization (Eq. 4) is an indicator over a conjunction of checks,

$$g_{\mathrm{feas}}(s_t,a)=\mathbf{1}\!\left[\phi_{\mathrm{crs}}\wedge\phi_{\mathrm{ext}}\wedge\phi_{\mathrm{res}}\wedge\phi_{\mathrm{temp}}\wedge\phi_{\mathrm{mod}}\wedge\phi_{\mathrm{prov}}\right],$$

each $$\phi$$ taking $$(s_t,a)$$ and testing a minimum precondition: valid CRS information, sufficient spatial extent, resolution compatibility, temporal support, modality availability, provenance consistency. The paper's examples of what this blocks are a spectral index without the required bands and a comparison across states with missing temporal support.

### The constrained optimization view

With $$\pi_\theta$$ a policy and $$\tau=(s_0,a_0,\dots,s_T)$$ a trajectory, orchestration becomes constrained trajectory optimization (Eq. 5):

$$\max_{\pi_\theta}\ \mathbb{E}_{\tau\sim P(\tau\mid\pi_\theta,\mathcal{T})}\!\left[\lambda_{\mathrm{ans}}R_{\mathrm{ans}}(s_T)+\sum_{t=0}^{T-1}\gamma^t r_{\mathrm{step}}(s_t,a_t,s_{t+1})\right]\ \text{s.t.}\ g_{\mathrm{feas}}(s_t,a_t)=1\ \forall t,\ C(\tau)\le B.$$

Here $$R_{\mathrm{ans}}$$ is terminal answer quality, $$\gamma\in(0,1]$$ a discount, $$C(\tau)$$ cumulative resource cost and $$B$$ a hard budget (compute, latency, memory or API usage). The step reward (Eq. 6) is

$$r_{\mathrm{step}}=\lambda_{\mathrm{geo}}\,q_{\mathrm{geo}}+\lambda_{\mathrm{phys}}\,r_{\mathrm{phys}}-\lambda_{\mathrm{cost}}\,c-\lambda_{\mathrm{irr}}\,r_{\mathrm{irr}},$$

with $$q_{\mathrm{geo}}\in[0,1]$$ a soft geospatial-quality score, $$r_{\mathrm{phys}}$$ physical validity, $$c$$ stepwise cost and $$r_{\mathrm{irr}}$$ a penalty on irreversible operations that reduce downstream flexibility; all $$\lambda$$ coefficients are positive. One possible definition of $$q_{\mathrm{geo}}$$ (Eq. 7) is a convex combination of five normalized sub-scores for CRS consistency, alignment, temporal validity, unit consistency and provenance, with $$\alpha_k\ge 0$$ and $$\sum_k\alpha_k=1$$. Feasibility asks whether a call is admissible; $$q_{\mathrm{geo}}$$ grades how well a call preserves quality "among feasible alternatives."

### Learned tools and deployment shift

Many EO tools are learned models, not deterministic operators, and they can degrade without any error signal when moved to a new region, resolution, modality or season. The paper's point (Section 5.4) is that an agent can follow a fully geo-valid trace and still get a wrong intermediate result, so "Observation reliability under domain shift therefore becomes a bottleneck that is independent of tool orchestration quality." It proposes a reliability score for each learned-tool output $$z_t$$ (Eq. 8),

$$q_t=Q_\psi(z_t,s_t),\quad q_t\in[0,1],$$

which can feed the uncertainty component $$u_{t+1}$$ of the next state, and a deployment-shift measure (Eq. 9), $$\Delta_{\mathrm{shift}}=d\big(p_{\mathrm{train}}(x,m,r,\tau),\,p_{\mathrm{test}}(x,m,r,\tau)\big)$$, the discrepancy $$d$$ between training and deployment distributions over observations, modality, resolution and temporal regime. A large $$\Delta_{\mathrm{shift}}$$ is "contextual evidence" that reliability may be falling. Adaptation (parameter-efficient tuning, threshold re-estimation, calibration) should itself be a decision the planner makes and the verifier checks.

### Training: supervised and reinforcement learning

Section 5.5 gives SFT and RL complementary roles. SFT stabilizes tool-call formats and structured arguments (CRS parameters, extents), through a standard sequence likelihood over model-generated reasoning and action units (Eq. 10). RL optimizes delayed, long-horizon decisions such as scale, modality and compute allocation, via a clipped surrogate objective (Eq. 11) and a discounted return (Eq. 12). Section 6.2 combines them as

$$\mathcal{L}_{\mathrm{hybrid}}=\mathcal{L}_{\mathrm{SFT}}+\eta\,\mathcal{L}_{\mathrm{RL}},\quad \eta\ge 0,$$

(Eq. 15). Eqs. 10 to 12 are standard forms; we read the paper's contribution as the claim that the reward and state they act on must be geo-aware. It also notes that designing rewards that capture these properties "while remaining automatically verifiable remains a central challenge."

### Planner, executor and verifier

The architecture is a Planner-Executor-Verifier decomposition over one shared structured EO state (Fig. 7 of the paper). The planner formulates hypotheses, sets spatial and temporal scope and chooses sensing modalities. The executor calls tools with explicit CRS, resolution, extent and temporal arguments and maintains the sequence of intermediate states. The verifier audits each transition. The paper's argument for this split is that decomposition should "mirror the structure of geospatial analysis rather than generic modular engineering patterns."

{% include figure.html src="/assets/img/posts/agentic-ai-remote-sensing/fig7-blueprint.png" caption="The paper's design blueprint: planner, executor and verifier all read and write one structured EO state (CRS, GSD, validity); the verifier's correction signal flows back into that state. Drawings from ChatGPT, per the paper's caption. Figure 7 from Munir et al. (2026), CC BY 4.0." alt="Block diagram with four columns: EO Context, Planner, Executor and Verifier (Validation), with arrows between them. Below them an oval labelled Structured EO Representation State (CRS, GSD, Validity) receives arrows from the first three columns, and a Correction Signal box feeds back from the Verifier. The verifier column lists spatial alignment and temporal checks, including a note that change may reflect seasonal vegetation, not flood damage." %}

The verifier is organized as a small taxonomy of audits rather than one check: geometric, temporal, radiometric/physical, provenance and statistical. Their scores combine as (Eq. 13)

$$V(s_t,a_t,s_{t+1})=\lambda_{\mathrm{geom}}v_{\mathrm{geom}}+\lambda_{\mathrm{temp}}v_{\mathrm{temp}}+\lambda_{\mathrm{phys}}v_{\mathrm{phys}}+\lambda_{\mathrm{prov}}v_{\mathrm{prov}}+\lambda_{\mathrm{stat}}v_{\mathrm{stat}},$$

with positive weights and each $$v\in[0,1]$$, and normalized for interpretability by dividing by the sum of the weights (Eq. 14), giving $$\tilde V\in[0,1]$$. Examples of what each audit covers: CRS compatibility and raster alignment (geometric); window overlap and absence of temporal leakage (temporal); valid reflectance or index ranges and consistent units (physical); tool versioning and parameter logging (provenance); uncertainty calibration and distribution-shift alarms (statistical). The weights $$\lambda$$ here are distinct from those in Eq. 6, a naming collision to keep in mind. It contrasts the verifier with LLM self-critique, which "primarily evaluates logical consistency," and says verifiers must "combine deterministic geospatial audits with probabilistic checks."


## The argument, step by step

**Step 1. EO tool calls change the state that later steps reason over.**
*The paper:* reprojection, resampling, aggregation and index computation "do not merely retrieve information; they modify the data that later steps must reason over" (Section 1.2). Geospatial tools are "stateful, order-dependent, and often computationally intensive" (Section 4.2), and some transformations are partly irreversible. Evidence is domain description and the flood example.
*Our assessment:* holds, and it is the strongest step. It is standard geospatial practice and needs no experiment. The word "irreversible" is accurate for lossy operations like resampling, though the paper does not separate those from reversible ones like many reprojections, so the "irreversible" label is coarser than it needs to be.

**Step 2. Therefore errors can propagate silently and a plausible final answer can hide invalid steps.**
*The paper:* the flood example (Fig. 2 of the paper) and a six-stage workflow diagram (Fig. 5 of the paper) from data selection to interpretation, with failure modes at each stage. Section 4.4 adds that agents' memory tracks short-term reasoning traces, not the validity of geospatial states, and that benchmarks such as GAIA, VISTA-Gym and DeepEyes score success "largely at the task level."
*Our assessment:* the logic holds, but the frequency is unmeasured. The examples are constructed, and the paper reports no frequency measurement of its own; Section 4.4 says only that its concern "is consistent with" evaluations such as GeoLLM-QA, GeoLLM-Engine, Geo-OLM and UnivEARTH. The claim "errors can propagate silently" is established; "they do so often in current systems" is not.

**Step 3. Internal evaluation is therefore insufficient, and self-improving agents may lock in wrong strategies.**
*The paper:* correctness in EO is externally grounded (physical validity, geospatial consistency). Self-improving agents that draw rewards from internal consistency, critics or judges "may converge toward stable but incorrect analytical strategies" (Section 2.4), citing a general finding that internally generated training signals can reinforce misaligned behavior.[^3]
*Our assessment:* plausible. The cited finding is about agents generally, not EO, and the paper offers no EO-specific demonstration, so this step is an inference from a general result plus domain reasoning.

**Step 4. Generic orchestration and tool-RL frameworks do not model these effects.**
*The paper:* ToolOrchestra, OctoTools and VerlTool "typically treat tools as interchangeable interfaces" and optimize when and in what order to call them; tool-RL work (Tool Zero, Tool-Augmented Policy Optimization, VISTA-Gym) "typically assume simplified cost structures" (Section 4.2).
*Our assessment:* this is the authors' characterization. It is reasonable for frameworks that aim to be domain-agnostic, but "typically" carries weight and a reader who maintains one of them may disagree.

**Step 5. Reliable tools can still produce wrong intermediate results.**
*The paper:* learned tools degrade under domain shift without explicit error signals (Section 5.4); an agent can have correct CRS, grid and window and still get a miscalibrated segmentation.
*Our assessment:* holds, and it is a useful limit on the framework itself: a geometric or temporal verifier cannot catch it. Only the statistical verifier and the reliability score $$q_t$$ address it, and those are the least specified parts of the proposal.

**Step 6. So agents need structured state, feasibility constraints, a verifier and trajectory-level evaluation.**
*The paper:* the framework of the previous section and the metrics below. The authors state that these are design patterns, not a prescribed implementation.
*Our assessment:* the remedy follows from the diagnosis, but it is a plausible design, not a demonstrated one. Nothing shows a verifier of this kind reduces the failures in Step 2, that its weights can be set sensibly, or that the added structure does not cost accuracy elsewhere. These gaps are testable, which is why the section after this one matters.

**Step 7. Agents are not the right tool for every EO task.**
*The paper:* Section 4.5 argues that atmospheric correction, radiometric calibration, reprojection to a predefined CRS, index computation, tiling, mosaicking and batch inference "depend primarily on consistent execution rather than adaptive reasoning," so they should be reliable operators inside a workflow, with agentic intelligence at the level of orchestration. Deployment may also be "premature when intermediate analytical states cannot be externally validated"; there the limit is "the absence of the observability and validation infrastructure," not agentic AI as such.
*Our assessment:* holds, and it is the most unusual and most useful step. It also constrains the rest: if validation infrastructure is the prerequisite, the verifier of Step 6 is a precondition for deployment, not an optional add-on.

### The proposed metrics

The evaluation proposal (Section 6.4) follows from Steps 2 and 6. With $$\tau=(s_0,a_0,\dots,s_T)$$, Pipeline Integrity is the fraction of steps whose normalized verifier score clears the threshold $$\delta\in[0,1]$$ (Eq. 18):

$$\mathrm{PI}(\tau)=\frac{1}{T}\sum_{t=0}^{T-1}\mathbf{1}\!\left[\tilde V(s_t,a_t,s_{t+1})\ge\delta\right].$$

The Trajectory Validity Score is its soft counterpart, the mean of $$\tilde V$$ over steps (Eq. 19). The Discounted Inconsistency Burden (Eq. 20) is a $$\beta^t$$-weighted average of step inconsistencies $$\ell_t$$, where $$\beta\in(0,1]$$ weights earlier inconsistencies more when $$\beta<1$$:

$$\mathrm{DIB}(\tau)=\frac{\sum_{t=0}^{T-1}\beta^t\ell_t}{\sum_{t=0}^{T-1}\beta^t}.$$

Cost-Aware Efficiency (Eq. 21) is $$\mathrm{Eff}(\tau)=R_{\mathrm{ans}}(\tau)/(1+C(\tau))$$, with $$R_{\mathrm{ans}}\in[0,1]$$ and a normalized or dimensionless cost $$C$$.[^4] Self-improvement is then constrained the same way (Eq. 16): maximize the self-generated reward $$R_{\mathrm{self}}(\tau)$$ only on trajectories where $$\tilde V\ge\delta$$ at every step, with an execution record $$\mathcal{H}(\tau)$$ of tools, parameters, data sources and pre/post states kept for auditing (Eq. 17).

## What would test it

The paper gives no experiments, so the thesis currently rests on reasoning. These are the experiments we think would confirm or refute it, using the paper's own list of benchmark requirements (Section 6.1: task families, tool set, success criteria, a split protocol that prevents spatial or temporal leakage, whether expert-validated intermediate traces exist, and operating constraints) as the specification.

1. **Fault-injection benchmark.** Build EO pipelines with known injected faults (CRS mismatch, wrong event window, resampling before alignment, unit error) and measure how often current agents (a) commit them and (b) notice them. This tests Step 2 directly, with a measured frequency.
2. **Verifier ablation.** Add each verifier audit (geometric, temporal, physical, provenance, statistical) separately and together to the same agent and report which injected faults each catches. This tests Step 6 and shows whether the five-part split is needed or whether one or two audits catch most of the failures.
3. **Metric validity.** Have domain experts grade intermediate steps on a set of trajectories, then check whether PI and TVS rank agents the way experts do, and whether they rank differently from final-answer accuracy. If trajectory metrics and final accuracy always agree, the proposal adds little.
4. **Sensitivity of the metrics.** Vary $$\delta$$, the weights in Eq. 13 and $$\beta$$, and report how agent rankings change.
5. **Constrained versus unconstrained self-improvement.** Train the same agent with and without the $$\tilde V\ge\delta$$ constraint of Eq. 16 and compare externally verified validity over iterations. This tests Step 3, which is the most inferential step.
6. **Learned-tool reliability.** Test whether a score such as $$Q_\psi$$ is calibrated under region and sensor shift, and whether routing on it reduces silent failures (Step 5).
7. **Agent versus fixed pipeline.** For the execution-oriented tasks of Section 4.5, compare an agent against a scripted operator on reliability and cost. This tests Step 7 and tells us where the boundary sits.

## Strengths

- **A clear, checkable framing.** The five assumptions (Fig. 3 of the paper) are specific enough to audit a given agent against, and each is paired with an EO counterexample.
- **A concrete failure example.** The flood trace (Fig. 2 of the paper) names four distinct failure modes; in our reading, since the figure pairs each failure with a verified step in the EO-native trace, it gives the later verifier taxonomy a motivating case.
- **Honest scoping.** Section 4.5 argues where agents should not be used, and the paper declines to claim a benchmark or a single architecture it has not built.
- **A formal vocabulary.** Separating hard feasibility (Eqs. 3-4) from graded quality (Eq. 7) and cost (Eq. 5) lets later work implement or critique each term.
- **Evaluation beyond the final answer.** Defining trajectory-level metrics, even untested, turns "intermediate validity matters" into something measurable.

## Weaknesses and limitations

**Stated by the authors.** The paper has no dedicated limitations section, but it states several. It says it is not a survey and proposes no single architecture. It says that designing reward signals that capture these properties while "remaining automatically verifiable remains a central challenge" (Section 5.5), and that learning reasoning policies jointly with structured EO state representations "that remain stable across regions, sensors, and acquisition conditions" is "a central challenge" (Section 5.2). It also notes that adapting learned tools to a deployment environment may be required (Section 5.4).

**Our assessment.**

- **No empirical support.** Every failure mode is argued or illustrated, none is measured. The flood example is illustrative, partly drawn with ChatGPT help, and the numbers are not from a run.
- **The verifier is assumed, not built.** Eq. 13 requires audits for physical plausibility and provenance that can each be scored in $$[0,1]$$. For some (CRS compatibility) that is easy; for others (is this change flood damage or seasonal vegetation, as in Fig. 7 of the paper) it is itself an open research problem. The paper does not say how the sub-scores or weights are obtained.
- **Under-specified metrics.** PI, TVS and DIB all depend on $$\tilde V$$, $$\delta$$ and $$\beta$$; Eff depends on a "normalized or dimensionless" cost defined only by examples (normalized runtime, tool-call budget, memory use, or API cost). Two groups using different choices will get non-comparable numbers.

## Open questions

- Which of the five verifier audits can be fully automated today, and which need human analysts or reference data? The paper's conclusion points to "carefully designed interfaces among agents, tools, and human analysts."
- How should uncertainty accumulate across steps? The state carries $$u_t$$, but the paper does not define how verifier scores or reliability estimates propagate through a trajectory.
- Are hard feasibility checks enough to remove the most common failures before any learned verifier is needed? If so, much of the benefit may come from the cheapest part of the proposal.
- How should benchmarks avoid spatial and temporal leakage in tasks where the agent itself chooses the scenes (the paper raises the split-protocol issue but does not give a protocol)?
- How well does the framework extend to other modalities the paper lists, such as SAR and reanalysis data, where "validity" is defined differently?

## Takeaways

- The paper argues that EO agents should be judged by the validity of every intermediate step, not only the final answer, and it names five assumptions to check generic agents against.
- It proposes a geospatial state, hard feasibility constraints, a multi-audit verifier and four trajectory-level metrics, none of which is tested.
- The most useful next step is empirical: a fault-injection benchmark and expert-graded trajectories would show whether the failure modes are common and whether the proposed metrics measure what they claim.

[^1]: Munir et al., ["Agentic AI for Remote Sensing: Technical Challenges and Research Directions"](https://arxiv.org/abs/2604.24919), arXiv 2604.24919 (v3, June 2026). Figures here are reused under CC BY 4.0, cropped from the PDF without their captions.
[^2]: Among EO agents the paper cites is REMSA, an LLM agent for foundation-model selection in remote sensing ([arXiv:2511.17442](https://arxiv.org/abs/2511.17442)); it points to two surveys, Talemi et al. (2026), "Agentic AI in Remote Sensing: Foundations, Taxonomy, and Emerging Systems", and Tang et al., as complementary coverage (Section 1.3).
[^3]: The paper's reference [94] (Shao et al., 2025); the authors describe it as finding that internally generated training signals can reinforce misaligned behavior.
[^4]: Section 6.4 of the paper defines these metrics (Eqs. 18-21). It describes $$\ell_t$$ as the inconsistency detected at step $$t$$, and $$\beta\in(0,1]$$ as a weight that favors earlier inconsistencies when $$\beta<1$$.
