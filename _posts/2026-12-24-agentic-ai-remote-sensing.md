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

## Why Earth observation is a different agent domain

This is a position paper (the arXiv comment reads "31 pages. Position Paper"), so it contains arguments, a proposed blueprint and proposed metrics, but no experiments.[^1] I review it on those terms. Its thesis is that Earth observation (EO) is moving from static prediction to multi-step analytical workflows, and that "EO is not a straightforward extension of generic agentic AI." Operations such as reprojection, resampling and compositing can silently propagate errors, and the authors call the resulting challenges structural rather than incidental.

Section 3 gives the domain reasons: spatial scale, resolution and global coverage; object ambiguity and context dependence; multi-modal, physics-driven measurements; temporal reasoning beyond sequential modeling; and physical constraints, geospatial validity and risk. The practical consequence is that a workflow can look coherent and still be scientifically wrong.

The paper's running example (its Fig. 2) is a flood-area estimate. A generic agent trace produces a plausible number through four failures: a temporal-window mismatch between pre- and post-event data, an incorrect transformation order, a CRS mismatch between layers, and a unit-conversion error when computing area. The EO-native trace matches the event window, reprojects to a common CRS, aligns the data to a shared grid and computes area from metadata.

## Five assumptions that break

Section 2.2 lists the implicit assumptions of generic agent frameworks, and Section 3 argues each fails in EO.

1. **Tools behave independently.** Tools are modeled as largely independent functions whose effects depend primarily on current inputs; Section 3 argues that in EO they depend on accumulated workflow state.
2. **Actions are reversible.** Bad actions are assumed recoverable with limited side effects.
3. **The environment exposes correctness.** Feedback is assumed sufficient to judge an action, with few effects appearing later.
4. **Errors are locally detectable.** Mistakes are assumed to show up near the step that caused them.
5. **Internal evaluation is sufficient.** Internal signals or reward proxies are assumed to track real task quality.

The common thread is that validity is external: it lives in geometry, time, physics and provenance, not in the agent's own transcript.

## An EO agent as a geospatial state updater

The paper's central definition is "An EO agent is a geospatial state updater": it selects parameterized tools, changes structured EO state, and must preserve geospatial and physical validity at every intermediate step. The definition appears in Section 1.1, and Section 5 formalizes the state. The state is a tuple

$$s_t = (x_t, c_t, r_t, e_t, \tau_t, m_t, u_t),$$

holding the data representation, CRS, resolution, spatial extent, temporal window, sensing modality and an uncertainty descriptor, with provenance and tool history as auxiliary metadata. Transitions are $$s_{t+1} \sim \mathcal{T}(\cdot \mid s_t, a_t)$$, and a feasibility predicate $$g_{\mathrm{feas}}$$, a conjunction of CRS, extent, resolution, temporal, modality and provenance checks, restricts which actions are allowed. Training is posed as maximizing answer quality plus discounted step rewards subject to $$g_{\mathrm{feas}}(s_t, a_t)=1$$ at every step and a cost budget $$C(\tau)\le B$$.

The proposed architecture is Planner–Executor–Verifier. The planner sets hypotheses, spatial and temporal scope and modalities; the executor calls tools with explicit parameters and tracks intermediate states; the verifier audits each state transition. The audit covers geometric, temporal, radiometric/physical, provenance and statistical checks, combined into a weighted verifier score $$V(s_t,a_t,s_{t+1})$$ that is normalized to $$\tilde V$$ by dividing by the sum of the weights (Section 5 of the paper).

## Where current agents fail

Section 4 names five limitations.

- **Transfer of Inappropriate Visual Priors.** Natural-image priors assume stable scales and boundaries, which break across sensors, resolutions and geometries.
- **Tool Orchestration and Tool-Aware Optimization.** Geospatial tools are stateful and order-dependent, yet frameworks treat them as interchangeable with simple costs.
- **Insufficient Supervision and Reward Signals.** Text-level or self-generated rewards do not guarantee spatial accuracy or physical validity.
- **Long-Horizon Fragility.** Errors accumulate across preprocessing, analysis and interpretation, while benchmarks mostly score the final task outcome and can hide invalid intermediate steps.
- **When Agentic AI Should Not Be Used in EO.** Reprojection, calibration, index computation, tiling and batch inference are better as reliable operators inside a workflow. Deploying agents is premature when intermediate states cannot be validated externally.

The last item is the most unusual for a paper on agents, and I think it is the most useful. The authors say the bottleneck there is missing observability and validation infrastructure, not agentic AI itself.

## Research directions and new metrics

Section 5 distils six design principles: Tool-Centered Agent Design; Structured Reasoning Over Scale, Time, and Modality; Tool Orchestration as Constrained Optimization; Learned Tools, Domain Shift, and Observation Reliability; Complementary Roles of Supervised and Reinforcement Learning; and Multi-Agent Decomposition as Geospatial Workflow.

Section 6 lists four research directions: Datasets and Benchmarks, Hybrid Learning Strategies, Constrained Self-Improvement, and Evaluation Beyond Accuracy. For self-improvement, the idea is to maximize self-generated reward only on trajectories whose every step has $$\tilde V \ge \delta$$.

The evaluation section proposes four trajectory-level metrics over $$\tau=(s_0,a_0,\dots,s_T)$$. Pipeline Integrity is the fraction of steps whose verifier score clears the threshold:

$$\mathrm{PI}(\tau)=\frac{1}{T}\sum_{t=0}^{T-1}\mathbf{1}\!\left[\tilde V(s_t,a_t,s_{t+1})\ge\delta\right].$$

The Trajectory Validity Score is its soft counterpart, the mean of $$\tilde V$$ over steps. The Discounted Inconsistency Burden is a $$\beta^t$$-weighted average of step-level inconsistencies $$\ell_t$$ (lower means less inconsistency). Cost-Aware Efficiency divides normalized answer quality by one plus a dimensionless cost.[^2]

## What we would want to see next

The framing is persuasive, and the five assumptions are a good checklist for anyone building EO agents. The flood example is concrete, and the "should not be used" section is honest about scope. Several things remain open, and the paper does not claim otherwise.

- **No empirical validation.** The failure modes are argued and illustrated, not measured. We would like to know how often they occur in existing agent systems, and whether a verifier reduces them. The paper notes that benchmarks such as GAIA, VISTA-Gym and DeepEyes score success mainly at the task level (Section 4.4).
- **Untested metrics.** The metrics are defined mathematically, but the paper reports no experiments using them. They depend on the verifier $$\tilde V$$, on the threshold $$\delta$$ and weighting $$\beta$$, and on a cost $$C$$ that the paper calls normalized or dimensionless without specifying how it is normalized.
- **The verifier is the hard part.** The blueprint assumes checks for physical plausibility and provenance can be automated well enough to score a step. How to build such a verifier is a research question, not a solved component.

A benchmark that injects known CRS, temporal and unit errors into pipelines and measures whether agents and verifiers catch them would turn this position into something testable.

[^1]: Munir et al., ["Agentic AI for Remote Sensing: Technical Challenges and Research Directions"](https://arxiv.org/abs/2604.24919), arXiv 2604.24919 (v3, June 2026).
[^2]: Section 6.4 of the paper defines these metrics (Eqs. 18-21). It describes $$\ell_t$$ as the inconsistency detected at step $$t$$, and $$\beta\in(0,1]$$ as a weight that favors earlier inconsistencies when $$\beta<1$$.
