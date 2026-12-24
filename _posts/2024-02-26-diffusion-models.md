---
title: "Diffusion Models for Generative Modeling"
description: "Why denoising step by step works, and the U-Net behind DDPM."
category: reviews
tags: [diffusion, generative]
tldr: "Destroy structure with noise step by step, then train a network to undo one small step at a time. DDPM does this by predicting the added noise with a U-Net."
paper:
  title: "Denoising Diffusion Probabilistic Models"
  authors: "Ho, Jain, Abbeel"
  venue: "NeurIPS 2020"
  arxiv: "https://arxiv.org/abs/2006.11239"
  code: "https://github.com/hojonathanho/diffusion"
---

## The core idea

Diffusion models generate data by learning to reverse a gradual corruption process. The idea comes from nonequilibrium thermodynamics, and the paper that introduced it puts it this way:[^1]

> The essential idea is to systematically and slowly destroy structure in a data distribution through an iterative forward diffusion process. We then learn a reverse diffusion process that restores structure in data, yielding a highly flexible and tractable generative model of the data.
{: .callout}

Why denoise step by step instead of generating an image in one shot? Estimating a small perturbation is far more tractable than describing the full data distribution with a single function whose normalizing constant cannot be computed analytically. Each reverse step only has to answer a local question: given this slightly noisy image, what does it look like with a little less noise?

DDPM (Ho et al., 2020) made this practical. It fixes the forward process, so nothing in it is learned, and trains one network to undo a single step of it.

## The forward process

The forward process gradually adds Gaussian noise to a data point $$x_0$$ over $$T$$ steps. With a variance schedule $$\beta_1,\dots,\beta_T$$, each step is

$$q(x_t \mid x_{t-1}) = \mathcal{N}\!\left(x_t;\ \sqrt{1-\beta_t}\,x_{t-1},\ \beta_t \mathbf{I}\right).$$

DDPM uses $$T=1000$$ and a linear schedule from $$\beta_1=10^{-4}$$ to $$\beta_T=0.02$$. Because every step is Gaussian, we do not need to simulate the chain. Define $$\alpha_t = 1-\beta_t$$ and $$\bar\alpha_t=\prod_{s=1}^{t}\alpha_s$$, and any noisy sample can be drawn directly from $$x_0$$:

$$q(x_t \mid x_0) = \mathcal{N}\!\left(x_t;\ \sqrt{\bar\alpha_t}\,x_0,\ (1-\bar\alpha_t)\mathbf{I}\right),$$

or equivalently

$$x_t = \sqrt{\bar\alpha_t}\,x_0 + \sqrt{1-\bar\alpha_t}\,\epsilon, \qquad \epsilon\sim\mathcal{N}(0,\mathbf{I}).$$

This closed form is what makes training cheap: pick a random $$t$$, noise the image in one shot, and ask the network to recover what was done. By $$t=T$$, $$\bar\alpha_T$$ is close to zero, so $$x_T$$ is almost pure Gaussian noise.

## The reverse process and training objective

Generation starts from $$x_T\sim\mathcal{N}(0,\mathbf{I})$$ and applies a learned reverse step $$p_\theta(x_{t-1}\mid x_t)$$, again a Gaussian, until it reaches $$x_0$$. The question is what the network should output. There are three options:

1. **The mean** of the reverse step directly.
2. **The original image** $$x_0$$. In my notes this is the weaker choice.
3. **The noise** $$\epsilon$$ that was added. This is the choice DDPM makes. Subtracting the predicted noise from the noisy image gives a slightly less noisy image.

The options are algebraically related: given $$x_t$$ and $$t$$, knowing any one of them determines the others. The noise parameterization turns out to train best, and it leads to a very simple objective:

$$L_{\text{simple}} = \mathbb{E}_{t,\,x_0,\,\epsilon}\left[\,\lVert \epsilon - \epsilon_\theta(x_t, t)\rVert^2\,\right].$$

Training is then a loop: sample an image, a timestep $$t$$ and noise $$\epsilon$$, form $$x_t$$ with the closed form above, and regress $$\epsilon_\theta$$ onto $$\epsilon$$ with mean squared error. Sampling runs the learned step $$T$$ times, starting from noise.

## Noise schedules

DDPM's linear schedule works, but it is not optimal. Nichol and Dhariwal observed two problems with it:[^2]

- It destroys the original image too rapidly.
- The last steps of the diffusion are largely uninformative, because the image is already nearly pure noise.

They proposed a cosine schedule, defined through $$\bar\alpha_t$$, that degrades the image more gradually and addresses both problems.

## Architecture

The network $$\epsilon_\theta$$ is a U-Net: an encoder that downsamples, a bottleneck in the middle, and a decoder that upsamples, with skip connections between matching resolutions. DDPM builds it from residual blocks combined with downsampling and upsampling blocks.

{% include figure.html src="https://miro.medium.com/v2/resize:fit:1084/1*KgT9m7wgbxyCWqmPqETCyQ.png" caption="A U-Net. Image: U-Net diagram, via Medium." alt="Diagram of a U-Net with downsampling and upsampling paths joined by skip connections" %}

Different amounts of noise are added at different time steps, so the network must know which step it is denoising. A sinusoidal embedding of $$t$$, the same kind used for positions in Transformers, is fed into every residual block to keep track of the time step.

## Improvements

Dhariwal and Nichol later proposed several updates to this architecture:[^3]

- Increase depth and decrease width, together with more attention layers and more attention heads.
- Use BigGAN residual blocks.
- Use Adaptive Group Normalization (AdaGN).
- Classifier guidance, which steers sampling with the gradients of a classifier. This is a topic of its own, so I leave it out here.

## My take

DDPM is appealing because the recipe is so simple: a fixed noising process, one network, and a plain regression loss. The price is sampling speed, since generation needs many sequential network evaluations. Much of the later work, including the schedule and architecture changes above, is about getting better samples from the same basic recipe.

<!-- TODO(owner): rewrite "My take" in your own words -->

[^1]: Sohl-Dickstein et al., ["Deep Unsupervised Learning using Nonequilibrium Thermodynamics"](https://arxiv.org/abs/1503.03585) (2015). The callout paraphrases the idea from its abstract rather than quoting it verbatim.
[^2]: Nichol and Dhariwal, ["Improved Denoising Diffusion Probabilistic Models"](https://arxiv.org/abs/2102.09672) (2021).
[^3]: Dhariwal and Nichol, ["Diffusion Models Beat GANs on Image Synthesis"](https://arxiv.org/abs/2105.05233) (2021).
