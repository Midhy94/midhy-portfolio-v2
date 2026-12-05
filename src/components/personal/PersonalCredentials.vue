<template>
  <section id="credentials" class="personal-credentials" aria-labelledby="credentials-heading">
    <div class="credentials-container container-editorial">
      <!-- Left Column: Sticky Editorial Sidebar -->
      <div class="credentials-sidebar">
        <div class="sidebar-sticky">
          <span class="section-tag font-mono">04 / CREDENTIALS</span>
          <h2 id="credentials-heading" class="sidebar-headline font-serif">
            Recognitions,<br>
            education &amp; <em class="headline-accent">certs.</em>
          </h2>
        </div>
      </div>

      <!-- Right Column: Verified Achievements, Education, Certifications & Languages -->
      <div class="credentials-content">
        <!-- Selected Achievements -->
        <div class="cred-block">
          <h3 class="block-heading font-mono">SELECTED ACHIEVEMENTS</h3>
          <div class="achievements-grid">
            <div
              v-for="ach in credData.achievements"
              :key="ach.id"
              class="achievement-row"
            >
              <span class="achievement-metric font-serif">{{ ach.metric }}</span>
              <div class="achievement-body">
                <h4 class="achievement-title">{{ ach.title }}</h4>
                <p class="achievement-detail">{{ ach.detail }}</p>
              </div>
            </div>
          </div>
        </div>

        <!-- Education & Certifications Two-Column Architectural Layout -->
        <div class="cred-split">
          <div class="cred-block">
            <h3 class="block-heading font-mono">EDUCATION</h3>
            <ul class="edu-list">
              <li v-for="edu in credData.education" :key="edu.id" class="edu-item">
                <div class="edu-top">
                  <span class="edu-degree">{{ edu.degree }}</span>
                  <span class="edu-year font-mono">{{ edu.year }}</span>
                </div>
                <span class="edu-inst">{{ edu.institution }}</span>
              </li>
            </ul>
          </div>

          <div class="cred-block">
            <h3 class="block-heading font-mono">CERTIFICATIONS</h3>
            <ul class="cert-list">
              <li v-for="cert in credData.certifications" :key="cert.id" class="cert-item">
                <div class="cert-top">
                  <span class="cert-title">{{ cert.title }}</span>
                  <span
                    class="cert-status font-mono"
                    :class="cert.status === 'Completed' ? 'is-complete' : 'is-pending'"
                  >
                    {{ cert.status }}
                  </span>
                </div>
                <span class="cert-issuer">{{ cert.issuer }}</span>
              </li>
            </ul>

            <div class="languages-bar">
              <h3 class="block-heading font-mono">LANGUAGES</h3>
              <div class="languages-row">
                <div
                  v-for="lang in credData.languages"
                  :key="lang.name"
                  class="lang-item"
                >
                  <span class="lang-name">{{ lang.name }}</span>
                  <span class="lang-level">{{ lang.proficiency }}</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { PERSONAL_CONTENT } from '@/data/portfolioData';

const credData = PERSONAL_CONTENT.credentials;
</script>

<style scoped lang="scss">
@use '@/styles/variables' as *;

.personal-credentials {
  padding: clamp(4.5rem, 7vw, 7rem) 0 clamp(5rem, 8vw, 7.5rem);
  border-top: 1px solid var(--color-border);

  .credentials-container {
    display: grid;
    grid-template-columns: clamp(280px, 28vw, 340px) 1fr;
    gap: clamp(2.5rem, 5vw, 5rem);
    align-items: flex-start;
  }

  .credentials-sidebar {
    .sidebar-sticky {
      position: sticky;
      top: 104px;
      display: flex;
      flex-direction: column;
      gap: 0.85rem;
    }

    .section-tag {
      font-size: 0.75rem;
      font-weight: 600;
      letter-spacing: 0.12em;
      color: var(--color-laterite);
      text-transform: uppercase;
    }

    .sidebar-headline {
      font-size: clamp(2.25rem, 3.6vw, 3.125rem);
      font-weight: 400;
      line-height: 1.12;
      letter-spacing: -0.025em;
      color: var(--color-ink);
      margin: 0;

      .headline-accent {
        font-style: italic;
        color: var(--color-laterite);
        font-weight: 400;
      }
    }
  }

  .credentials-content {
    display: flex;
    flex-direction: column;
    gap: clamp(3rem, 5vw, 4rem);
  }

  .block-heading {
    font-size: 0.72rem;
    font-weight: 600;
    letter-spacing: 0.14em;
    color: var(--color-muted);
    margin: 0 0 1.25rem;
  }

  .achievements-grid {
    display: flex;
    flex-direction: column;
  }

  .achievement-row {
    display: grid;
    grid-template-columns: 165px 1fr;
    gap: 1.5rem;
    padding: 1.25rem 0;
    border-bottom: 1px solid var(--color-border);
    align-items: baseline;

    &:first-child {
      padding-top: 0;
    }

    .achievement-metric {
      font-size: 1.35rem;
      font-weight: 400;
      color: var(--color-laterite);
      letter-spacing: -0.015em;
    }

    .achievement-title {
      font-size: 1rem;
      font-weight: 600;
      color: var(--color-ink);
      margin: 0 0 0.25rem;
    }

    .achievement-detail {
      font-size: 0.925rem;
      line-height: 1.6;
      color: var(--color-muted);
      margin: 0;
    }
  }

  .cred-split {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: clamp(2.25rem, 4vw, 3.5rem);
    align-items: flex-start;
  }

  .edu-list,
  .cert-list {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
  }

  .edu-item,
  .cert-item {
    padding: 1rem 0;
    border-bottom: 1px solid var(--color-border);
    display: flex;
    flex-direction: column;
    gap: 0.25rem;

    &:first-child {
      padding-top: 0;
    }
  }

  .edu-top,
  .cert-top {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: 0.75rem;
  }

  .edu-degree,
  .cert-title {
    font-size: 0.95rem;
    font-weight: 600;
    color: var(--color-ink);
    line-height: 1.35;
  }

  .edu-year {
    font-size: 0.75rem;
    color: var(--color-muted);
    flex-shrink: 0;
  }

  .edu-inst,
  .cert-issuer {
    font-size: 0.85rem;
    color: var(--color-muted);
    line-height: 1.45;
  }

  .cert-status {
    font-size: 0.65rem;
    letter-spacing: 0.08em;
    text-transform: uppercase;
    padding: 0.2rem 0.55rem;
    border-radius: var(--radius-full);
    flex-shrink: 0;

    &.is-complete {
      background-color: rgba(16, 185, 129, 0.12);
      color: #065F46;
    }

    &.is-pending {
      background-color: rgba(225, 75, 39, 0.1);
      color: var(--color-laterite);
    }
  }

  .languages-bar {
    margin-top: 2.25rem;

    .languages-row {
      display: flex;
      flex-direction: column;
      gap: 0.6rem;
    }

    .lang-item {
      display: flex;
      justify-content: space-between;
      align-items: baseline;
      padding-bottom: 0.55rem;
      border-bottom: 1px solid var(--color-border);
    }

    .lang-name {
      font-size: 0.925rem;
      font-weight: 600;
      color: var(--color-ink);
    }

    .lang-level {
      font-size: 0.85rem;
      color: var(--color-muted);
    }
  }
}

@media (max-width: 960px) {
  .personal-credentials {
    .credentials-container {
      grid-template-columns: 1fr;
      gap: 2.5rem;
    }

    .credentials-sidebar .sidebar-sticky {
      position: static;
    }

    .cred-split {
      grid-template-columns: 1fr;
      gap: 2.25rem;
    }
  }
}

@media (max-width: 640px) {
  .personal-credentials {
    .achievement-row {
      grid-template-columns: 1fr;
      gap: 0.35rem;
    }
  }
}
</style>
