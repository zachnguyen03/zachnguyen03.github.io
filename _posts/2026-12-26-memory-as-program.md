---
title: "Memory as Program: Executing an Agent's Experience Instead of Rereading It"
description: "Web-agent memory that filters and scores candidate actions with code, rather than sitting in the prompt."
category: reviews
tags: [agents, memory]
tldr: "MemAP stores every agent step as a symbolic record and runs fixed programs over those records to block actions that failed before and rank the rest by recorded returns. It reaches 61.9% on WebArena with GPT-4o, and its ablations show that executing the same information beats putting it in the prompt."
paper:
  title: "Memory as Program: Should Agents Run Their Experience Instead of Rereading It?"
  authors: "Tang, Li et al."
  venue: "ICLR 2027"
  arxiv: "https://arxiv.org/abs/2612.38570"
  code: "https://github.com/MemoryAsProgram/MemAP-code"
---

## The paper at a glance

Most memory systems for LLM agents retrieve past experience and paste it into the prompt. Whether a recorded failure actually stops the agent from repeating it is then left to the model. Memory as Program (MemAP), from A\*STAR's CFAR/IAIC and the National University of Singapore, changes where memory acts. Each past step becomes a structured record (context, action, return, admissibility label), and a small family of fixed, executable functions uses those records to decide which candidate actions are allowed and how they rank. An LLM reflection step then revises the records, a transferability graph and two thresholds after every trajectory, while the functions themselves never change.

The paper evaluates on WebArena, a sandboxed benchmark of 812 web tasks, and reports 61.9% overall success with GPT-4o and 68.7% with GPT-5 (Table 1).[^1] The authors list four contributions at the end of Section 1:

1. Memory as Program, a decision-making framework whose executable functions determine action admissibility and value from accumulated experience.
2. Structural retrieval coupled with action valuation: transferability decides which records are retrieved and how much their returns count, while admissibility constraints and novelty guide selection and exploration.
3. Learning *how* experience is used: records, transfer relations and decision thresholds are updated from interaction feedback, with the function definitions held fixed.
4. Experiments: improved WebArena success, transfer to held-out real websites (Amazon and Target), retrieval that degrades less as memory grows, a 28.8-point gain from executing constraints and values over applying the same information in context, and the fewest tokens per solved task among the compared methods.

## Background and problem setting

**Agent memory today.** The paper groups existing approaches by what they store: consolidated facts, hierarchical working memory, distilled reasoning patterns such as ReasoningBank,[^2] reusable workflows (Agent Workflow Memory, AWM), interlinked notes (A-MEM), or compiled skills that run as subroutines (ASI, SkillWeaver). Its observation is that, whatever is stored, it reaches the decision the same way: as context for the model to interpret. In the paper's words, memory used this way "remains context rather than control".

**The gap.** Two things follow from memory-as-context. A recorded failure is only advice, so the model can override it when its own prior prefers the failed action. And updating memory changes what the model reads, not how its next decision changes. Skill libraries go further by making experience executable, but a skill applies as a whole when its preconditions match. MemAP instead keeps every step as a record and uses records to filter and score individual candidate actions.

**Closest neighbour.** NesyProAct, a neuro-symbolic web agent from an overlapping group of authors, checks symbolic predicates against the current state before committing actions. The paper treats it as the baseline that "isolates our contribution": both symbolize experience, but MemAP executes the resulting structures as admissibility and value signals.

**Prior ideas reused.** Section 2 is explicit that no single operation is new. Precondition checks come from classical STRIPS planning, blocking unsafe actions from shielding in safe RL, retrieval by similarity from case-based reasoning, valuing actions by recorded returns from episodic control,[^3] and steering towards rarely tried actions from count-based exploration. The claimed contribution is composing retrieve, filter, score and explore into one executable procedure built from the agent's own trajectories, with no domain model and no training.

**Terms used below.** A *record* is one stored step. Its *return* $$r$$ is a feedback score for that step and its *admissibility label* $$\ell \in \{0,1\}$$ marks whether the action was acceptable in that context; both are assigned by an LLM reflection agent, not read from an environment reward. *Transferability* is a learned weight saying how far experience in one symbolic context applies to another. *Hit@5* is the fraction of queries for which the annotated best precedent appears among the top five retrieved records. The *repeated-error rate* is the fraction of selections that land on an action already recorded as failed.

## Method

### Overview

At each step the base policy (GPT-4o or GPT-5 in a ReAct-style loop) proposes $$k = 5$$ candidate actions in one call. MemAP then runs four programs: retrieval picks transferable records, the constraint program removes candidates marked inadmissible in an identical symbolic context, and the value and novelty programs score what is left. A control rule exploits the best-valued action if its support is strong enough and otherwise explores. After the trajectory, the reflection agent updates the program state. Fig. 2 of the paper lays out this compose, execute and evolve cycle.

Definition 3.1 formalizes the idea. A program state $$\Phi_t$$ configures a family of executable functions $$F_{\Phi_t}$$, and running them on the base policy induces a new decision rule:

$$\Phi_t \mapsto F_{\Phi_t} \;\Longrightarrow\; F_{\Phi_t} : (x_t, \pi_\theta) \mapsto \pi_{\theta,\Phi_t}(\cdot \mid x_t).$$

Here $$x_t$$ is the decision context at step $$t$$, $$\pi_\theta$$ the base LLM policy, and $$\pi_{\theta,\Phi_t}$$ the policy after memory has acted on it. The point of the notation is that memory changes the decision rule only through $$\Phi_t$$; the functions are fixed code.

### Records and the symbolic interface

The memory bank holds records $$m_i = \langle s_i, q_i, a_i, r_i, \ell_i \rangle$$: state, task query, action, return and admissibility label. An LLM parser $$u$$ maps each context $$(s, q)$$ to a typed relational structure (Eq. 2):

$$u(m) = \left\langle \{(e_i, \zeta^e_i, p_i)\}_{i=1}^{N_m},\; \{(e_i, e_j, \zeta^r_{ij}, p_{ij})\}_{(i,j)} \right\rangle,$$

where $$e_i$$ is an entity, $$\zeta^e_i$$ and $$\zeta^r_{ij}$$ are entity and relation types from a shared vocabulary, and $$p_i$$, $$p_{ij}$$ are sets of predicates. Appendix D shows what this means in practice: "What is the top-1 best-selling brand in Quarter 1 2022" becomes a *lookup* query with one entity of type *product* and a constraint *time = Quarter 1 2022*. The parser prompt lets the LLM coin new entity types when none fits.

Why this representation? The paper's argument (Appendix A.2) is that a dense text embedding puts "find the nearest McDonald's to the airport" and "find the farthest McDonald's to the airport" almost on top of each other, while the useful precedent is "find the nearest Starbucks to the school". A symbolic decomposition keeps the procedural shape separate from the entities that fill it.

### Transferability graph

MemAP keeps a graph $$G = (V, E)$$ over parsed contexts, with $$E: V \times V \to [0,1]$$ (Eq. 3). The weight $$E(u(m_j), u(m_i))$$ measures how far experience in $$m_j$$'s context transfers to $$m_i$$'s, written $$\sigma_G(m_i, m_j)$$. Unseen contexts are added before their first query with fixed initial weights, and reflection revises the weights. Appendix F shows learned cells: for a product query with an equality time constraint, transfer from order queries is 0.750 for equality and 1.000 for both $$\le$$ and $$\ge$$. Together with the record bank and two thresholds, $$G$$ is the program state.

### Retrieval program

$$F_R(x, \mathcal{M}_t) = \{ m_j \in \mathcal{M}_t \mid \sigma_G(x, m_j) \ge \tau_{\text{sim}} \}.$$

Records whose transferability to the current context $$x = (s, q)$$ reaches the threshold $$\tau_{\text{sim}}$$ form the retrieved set $$\mathcal{M}^*(x)$$. The definition writes $$\sigma_G$$ between two records, and the retrieval equation applies it between the current context and a record; since the parser applies equally to the current context, this is the same graph lookup with $$u(x)$$ in place of $$u(m_i)$$.

### Constraint program

$$F_C(\mathcal{M}_t, x, a_i) = \prod_{m_j \in \mathcal{M}_{t,a_i},\; u(x_j) = u(x)} \ell_j, \qquad \mathcal{A}_C(\mathcal{M}_t, x) = \{ a_i \in \mathcal{A}_k \mid F_C(\mathcal{M}_t, x, a_i) = 1 \}.$$

$$\mathcal{A}_k$$ is the set of $$k$$ sampled candidates, and $$\mathcal{M}_{t,a_i}$$ the records with the same action. The product runs only over records whose symbolic context matches the current one exactly, so a single inadmissible label in that context removes the action, and a candidate with no matching record passes (the empty product is 1). If every candidate is removed, MemAP asks for fresh proposals. Note that the constraint uses the full bank $$\mathcal{M}_t$$ with exact matching, not the transferability-filtered set, so in effect constraints are narrow and values broad (our reading).

### Value and novelty programs

$$F_V(x, a_i, \mathcal{M}^*) = \frac{1}{\lvert \mathcal{M}^*_{a_i} \rvert} \sum_{m_j \in \mathcal{M}^*_{a_i}} \sigma_G(x, m_j)\, r_j, \qquad F_N(x, a_i, \mathcal{M}^*) = -\frac{1}{\lvert \mathcal{M}^*_{a_i} \rvert} \sum_{m_j \in \mathcal{M}^*_{a_i}} \sigma_G(x, m_j).$$

$$\mathcal{M}^*_{a_i}$$ holds the retrieved records for action $$a_i$$. The value score is the mean of transferability-weighted returns; the novelty score is the negative mean transferability of the precedents. Both are zero when an action has no retrieved precedent, which makes an uncovered action the most novel (all covered actions have negative novelty) while giving it no exploitation value. One consequence, our inference: because $$F_V$$ is a mean rather than a sum, one highly transferable success counts as much as many.

### Control rule

$$a^* = \begin{cases} \arg\max_{a_i \in \mathcal{A}_C} F_V(x, a_i, \mathcal{M}^*(x)) & \text{if } \max_{a_i \in \mathcal{A}_C} F_V(x, a_i, \mathcal{M}^*(x)) \ge \tau_R, \\ \arg\max_{a_i \in \mathcal{A}_C} F_N(x, a_i, \mathcal{M}^*(x)) & \text{otherwise.} \end{cases}$$

With $$\tau_R > 0$$, the agent exploits when some admissible action has enough return support and otherwise picks the least-covered action. This is the episodic-control and count-based-exploration pairing from Section 2, applied to LLM-proposed candidates.

### Program evolution

At update round $$k$$ the state is $$\Phi_k = (\mathcal{M}_k, G_k, \tau_{\text{sim},k}, \tau_{R,k})$$ (Eq. 6), and after each trajectory (Eq. 7):

$$\Phi_{k+1} = \mathrm{Reflect}_{\mathrm{LLM}}\!\left(\Phi_k, \{(x_t, \mathcal{M}^*_k(x_t), a_t)\}_{t=1}^{T}, R\right),$$

where $$T$$ is the number of steps and $$R$$ holds observed action outcomes and the task result. The reflection agent assigns or revises returns and labels, updates graph weights and adjusts both thresholds. It also receives every candidate the constraint program rejected together with the record that rejected it, so a wrong constraint can be traced and lifted; the paper calls constraints binding at each decision yet "defeasible". The design rationale is auditability: each exclusion and score points back to specific records.

## Experimental setup

**Benchmarks.** WebArena (812 tasks over Shopping, Admin, Reddit, GitLab, Map and cross-site tasks) with the standard evaluator, which checks the final environment state for a binary success signal. Ablations and cost analyses use WebArena-Lite (165 tasks, stated in Appendix A.9). Transfer uses 39 Amazon and 36 Target no-login tasks, listed in Appendix G, with memory built on WebArena-Lite Shopping and held fixed. Online-Mind2Web (300 tasks on 136 live websites, scored by the official WebJudge evaluator) is reported in Appendix A.11, starting from empty memory.[^4]

**Backbones and actions.** GPT-4o and GPT-5; the parser, proposer and reflection agent share the backbone in the main runs. Actions are WebArena's default BrowserGym set (click, fill, scroll, goto, and so on; Table 19). Action targets are matched across pages by accessible name and local structure, not by numeric element IDs.

**Baselines.** Single-agent systems (ReAct, Tree Search, Branch-and-Browse, API-Based Agent, Plan-MCTS, AgentOccam, WebDART, WebOperator, WebNavigator), multi-agent systems (WebPilot, WALT) and memory-augmented agents (A-MEM, ASI, SkillWeaver, AWM, CER, NesyProAct). Only A-MEM and ASI were run under the authors' GPT-4o configuration; all other numbers are taken from the cited papers under their original settings (Table 1 footnote).

**What is missing for reproduction.** The paper gives no initial values for $$\tau_{\text{sim}}$$, $$\tau_R$$ or the initial graph weights, no rule for how reflection adjusts the thresholds, no step budget value, and no reflection prompt in the text (only the parser prompt appears, in Appendix E). Code is released, so these may be recoverable from the repository.

## Results

| Setting | Result | Table |
|---|---|---|
| WebArena overall, MemAP GPT-4o / GPT-5 | 61.9 / 68.7 | 1 |
| WebArena overall, NesyProAct GPT-4o | 58.2 | 1 |
| WebArena overall, WebOperator GPT-4o (best non-memory) | 54.6 | 1 |
| WebArena overall, A-MEM / ASI / AWM GPT-4o | 27.7 / 29.4 / 35.5 | 1 |
| Three-run mean, MemAP GPT-4o / GPT-5 | 61.7 ± 0.1 / 68.4 ± 0.8 | 6 |
| WebArena-Lite, MemAP / NesyProAct / NSI (GPT-5) | 62.4 / 49.1 / 49.7 | 7 |
| Amazon / Target success, MemAP vs A-MEM | 25.6 vs 15.4 / 19.4 vs 11.1 | 2 |
| Online-Mind2Web, MemAP / NesyProAct / ASI | 32.3 / 27.0 / 16.0 | 17 |
| Tokens per solved task, MemAP / A-MEM / NesyProAct | 125.1k / 218.5k / 242.4k | 8 |

### WebArena

{% include figure.html src="/assets/img/posts/memory-as-program/memap-webarena-memory.svg" caption="Overall WebArena success of the memory-augmented agents in Table 1, all with a GPT-4o backbone. Only A-MEM and ASI were run by the authors; the others are numbers reported in the cited work. Chart by us from Table 1 of the paper." alt="Horizontal bar chart. MemAP 61.9, NesyProAct 58.2, CER 36.7, AWM 35.5, SkillWeaver 29.8, ASI 29.4, A-MEM 27.7." %}

The chart above shows two clusters. Text-, workflow- and skill-based memory sits between 27.7% and 36.7%; the two systems that act on the candidate set reach 58.2% (NesyProAct) and 61.9% (MemAP). The 26–34-point margins over A-MEM, ASI and AWM are large, but only A-MEM and ASI share MemAP's evaluation configuration, and both score well below the GPT-4o numbers that other papers report for strong single agents. The comparison that carries the paper's thesis is the one against NesyProAct: +3.7 points overall, ahead in five of six domains, behind on Reddit (77.4 against 85.8). The largest margins are on Admin (59.3 against 47.6) and Cross-site (52.1 against 41.7). Against the best non-memory GPT-4o agent, WebOperator (54.6), MemAP is ahead by 7.3 points and in all six domains.

With GPT-5, every domain improves, most on Map (+15.6) and Admin (+9.4). Table 6 repeats the full benchmark three times: overall standard deviations are 0.1 points (GPT-4o) and 0.8 (GPT-5), and per-domain deviations range from 0.3 to 3.3. That is welcome evidence of stability, but it covers MemAP only; baselines have single numbers.

### Retrieval under memory growth

Appendix A.2 isolates retrieval. Two annotators mark the most borrowable precedent for 44 sampled queries from a corpus of 2,605 steps over 184 shopping tasks; the gold record stays in the library while random distractors are added. From 59 to 2,325 experiences, MemAP's Hit@5 falls from 0.98 to 0.84, a dense retriever (all-MiniLM-L6-v2) from 0.80 to 0.51, and A-MEM from 0.77 to 0.42. MemAP ends at twice A-MEM's value and 33 points above the dense retriever. NesyProAct stays at 0.22–0.23 throughout, because its skills match only when preconditions hold. The paper also repairs two defects in A-MEM's released retrieval path, which raises it only to 0.43. This is a careful protocol, but it uses one site and 44 queries.

### Repeated failures

{% include figure.html src="/assets/img/posts/memory-as-program/memap-repeated-errors.svg" caption="Repeated-error rate on 62 WebArena GitLab decision points with a recorded failure, all methods given the same oracle memory (GPT-4o). Error bars are the 95% bootstrap intervals printed in the table. Chart by us from Table 5 of the paper." alt="Grouped bar chart of repeated-error rates. All points: no memory 0.268, A-MEM 0.106, NesyProAct 0.042, MemAP 0.003. Prior-conflict points: no memory 0.965, A-MEM 0.306, NesyProAct 0.153, MemAP 0.012." %}

The probe (Appendix A.3) gives every method the same records for a decision context and asks whether it picks an action already recorded as failed. On the 17 prior-conflict points, where the memory-free agent picks the failure in at least three of five queries, A-MEM still repeats it 30.6% of the time and NesyProAct 15.3%, against 1.2% for MemAP. This cleanly shows that text memory can be overridden by the model's preference. In our reading, it is also close to true by construction for MemAP: once a failure is recorded in the identical context, the constraint program deletes the action deterministically. The probe measures enforcement, not judgement.

### Transfer and cost

On held-out sites (Table 2), MemAP leads on both Amazon (25.6%) and Target (19.4%) and uses fewer steps on successful runs (12.8 and 12.2). With 39 and 36 tasks, these rates correspond to roughly ten and seven solved tasks (our arithmetic), so differences of a few tasks move them by several points. A-MEM falls below the no-memory agent on Target (11.1 against 13.9), which the paper uses to argue that stored experience does not guarantee positive transfer. On Online-Mind2Web, MemAP leads at every difficulty level, though the NesyProAct and ASI numbers are those reported by Xiang et al. under the same setting rather than rerun.

On cost (Table 8, WebArena-Lite), MemAP makes 12.2 LLM calls per task against 7.7 for ReAct and 20.3 for NesyProAct, with 33.44 s latency against 61.19 s for NesyProAct. Its tokens per solved task (125.1k) are the lowest of the five methods instrumented; since its tokens per task (70.9k input) are close to A-MEM's (65.3k), the difference comes mostly from its higher success rate (our reading). The programmatic engine itself takes 1.71 s per task on CPU.

## Ablations: what drives the gains

Except for the robustness study (last bullet), all ablations run on WebArena-Lite with GPT-4o, where full MemAP scores 57.9%.

{% include figure.html src="/assets/img/posts/memory-as-program/memap-ablations.svg" caption="Success on WebArena-Lite (GPT-4o) when a program is removed or memory is dropped (light bars, Table 3) or when memory is applied by the LLM in context (dark bars: Memory as Context from Table 3, the three instructed controls from Table 13). Chart by us from Tables 3 and 13 of the paper." alt="Horizontal bar chart: full MemAP 57.9; values applied in context 50.3; without scoring 40.9; without constraint 34.5; constraints applied in context 33.9; without evolution 33.5; without structural retrieval 31.8; both applied in context 29.1; Memory as Context 22.7; no memory 11.5." %}

- **Every component matters (Table 3).** Replacing structural retrieval with embedding retrieval gives 31.8%, removing scoring 40.9%, removing the constraint program 34.5%, freezing evolution 33.5%. No memory gives 11.5%.
- **Constraints and values are complementary (Table 12).** Over a variant with neither program (27.3%), the constraint program alone adds 13.6 points and the value program 7.2, but both together add 30.6. A naive gate that bans any action that ever failed on the same page drops to 18.2%, below having neither, because it ignores task context and never lifts a ban.
- **Execution, not information (Tables 3 and 13).** This is the most informative experiment. Memory as Context, with experiences and candidates in the prompt, reaches 22.7%. Giving the LLM exactly the structured inputs each program sees, plus the exact rules, reaches 29.1%. Executing only the constraints in code (values still in context) gives 50.3%; executing only the values gives 33.9%. Even when instructed with hard rules, the LLM still executed a constraint-violating action in 5.7% of the states where a constraint applied. The information is held fixed and only the executor changes, so this isolates the paper's central claim well.
- **Weaker helper models (Table 11).** Swapping the parser for GPT-4o-mini costs 8.8 points; swapping reflection costs 3.4; both together leave 45.5%.
- **Robustness to wrong memory (Table 14).** Corrupting one quantity at 86 critical decisions in 60 solved shopping tasks lowers round-1 success, most for flipped admissibility labels (98.3% clean down to 23.3%). With reflection, success returns to 88.3–96.7% by round 3 across the poisoned conditions; without it, flipped labels stay at 6.7%. Naturally occurring errors over 100 shopping tasks total 0.30 per task (Table 16).

What the ablations do not establish. The text is inconsistent about the evolution ablation: Section 4.4 first says memory records "continue to accumulate" while weights and thresholds stay fixed, then describes the same variant as "Freezing memory records, transfer relations, and decision thresholds". Which reading is correct changes what the 24.4-point drop means. There is no sensitivity study for $$k$$, $$\tau_{\text{sim}}$$ or $$\tau_R$$, and the ablations report no run-to-run variance on 165 tasks, where one task is about 0.6 points. Finally, the poisoning study tests recovery on tasks that were already solved, with corrupted items chosen at the decisions that matter, which is a useful stress test but not the same as recovering from errors on unseen tasks.

## Strengths

- **A clean, falsifiable thesis with the right control.** The in-context controls in Table 13 hold the information fixed and vary only who applies it, and the 28.8-point gap answers the title question directly for this setting.
- **Explicit, auditable decisions.** Every exclusion and score traces to records (Section 3.4), and the case study in Appendix A.10 shows a wrongly blocked "Search" click being diagnosed and restored by reflection.
- **Honest negative cases.** The paper keeps NesyProAct's Reddit lead and A-MEM's negative transfer on Target in view rather than smoothing them over, and reports the failure of the naive gate.
- **Cost and variance reporting.** Per-call token and latency breakdowns (Tables 8–10) and three-run variance for the main result (Table 6) are more than most agent papers provide.
- **Breadth of probes.** Retrieval scaling, repeated errors, poisoning and naturally occurring errors each target one link in the memory-to-action chain.

## Weaknesses and limitations

**Stated by the authors.**

- The evaluation covers web tasks only; extending the symbolic interface to other environments is left open (Conclusion, Appendix A.11).
- An incorrect record can exclude a valid action until reflection revises it, and recovery from poisoning stays below the clean-memory reference.
- Where page structure is hard to parse, few records match and MemAP falls back to its base policy with novelty-guided exploration.
- Cross-site evaluation is limited to no-login search and navigation tasks on Amazon and Target.

**Our assessment.**

- **Most of Table 1 is not apples-to-apples.** Only A-MEM and ASI were rerun; NesyProAct and the other baselines come from their papers under original settings. The headline margin over NesyProAct (3.7 points) is therefore a cross-paper comparison, and CER, SkillWeaver and WebDART averages cover fewer domains.
- **Returns and labels are LLM judgements.** The "return-grounded" values rest on rewards assigned by the reflection agent, not on environment rewards; Table 16's error audit helps, but covers 100 shopping tasks.
- **Hand-designed functions, learned state.** The programs are fixed by the authors and the parser's entity vocabulary can be extended by the LLM. "No domain model" holds, but the design encodes strong assumptions (exact-context constraints, mean-weighted returns) that are not ablated.
- **Small transfer samples.** 39 and 36 held-out tasks, single runs, no intervals.
- **Inconsistent evolution-ablation description**, as noted above, and an Appendix B reference to "Eq. (3.3)" that matches no numbered equation.
- **Shared authorship with the closest baseline.** NesyProAct and NSI share authors with this paper.[^5] That is common and not a problem in itself, but it makes an independent rerun of the comparison more valuable.

> The paper's strongest evidence is not the leaderboard number but the controlled swap: the same structured memory, applied by code instead of by the LLM, moves WebArena-Lite success from 29.1% to 57.9%.
{: .callout}

## Open questions

1. How does MemAP fare against NesyProAct and WebOperator when all three are rerun under one configuration and evaluator, with several seeds?
2. Does the constraint program's advantage survive in environments where the same symbolic context can legitimately need different actions over time (stochastic or changing pages)?
3. How sensitive are results to $$k$$, the initial thresholds and initial graph weights, and does reflection converge to similar thresholds from different starting points?
4. Which reading of the evolution ablation is correct, and what happens if records accumulate but labels are never revised?
5. Can the parser vocabulary and graph transfer across websites with different schemas, beyond shopping-to-shopping transfer, for example into GitLab-like tools?

## Takeaways

- Executing memory as filters and scores, instead of rereading it, gives a large and well-controlled gain on WebArena-Lite: 57.9% against 29.1% with identical information in context.
- The WebArena headline (61.9% with GPT-4o) leads the evaluated memory agents, but most baseline numbers are copied from other papers, and the margin over NesyProAct is modest.
- The design trades flexibility for enforceability: recorded failures become hard constraints, which works only because an LLM reflection step can revise wrong records afterwards.[^6]

[^1]: Zhou et al., ["WebArena: A Realistic Web Environment for Building Autonomous Agents"](https://arxiv.org/abs/2307.13854), ICLR 2024.
[^2]: Ouyang et al., ["ReasoningBank: Scaling Agent Self-Evolving with Reasoning Memory"](https://arxiv.org/abs/2509.25140), ICLR 2026.
[^3]: Blundell et al., ["Model-Free Episodic Control"](https://arxiv.org/abs/1606.04460), 2016. MemAP's value program plays the same role, with returns kept as explicit records rather than in a learned table.
[^4]: Xue et al., ["An Illusion of Progress? Assessing the Current State of Web Agents"](https://arxiv.org/abs/2504.01382), 2025, which introduces Online-Mind2Web and an LLM-as-a-judge evaluator; MemAP uses its official WebJudge evaluator.
[^5]: NSI is Shao et al., ["Lifting Traces to Logic: Programmatic Skill Induction with Neuro-Symbolic Learning for Long-Horizon Agentic Tasks"](https://arxiv.org/abs/2605.01293), ICML 2026. NesyProAct is Xiang et al., an ICLR 2026 workshop paper. Both share authors with MemAP, per the paper's reference list.
[^6]: In the poisoning study, 89.5% of deliberately flipped admissibility labels were revised by round 3 (Appendix A.10); in ordinary runs, 81.8% of naturally occurring label errors were repaired by the end of 100 tasks (Table 16).
