import type { Question } from './types'

type ImageSize = { width: number; height: number }

const IMAGE_RE = /!\[[^\]]*]\(([^)]+)\)/g
const sizes = new Map<string, ImageSize>()
const held = new Map<string, HTMLImageElement>()

export function imageUrl(path: string) {
  if (/^[a-zA-Z]:\\/.test(path)) return `/api/external-asset?path=${encodeURIComponent(path)}`
  if (path.startsWith('assets/')) return `/${path.split('/').map(encodeURIComponent).join('/')}`
  return path
}

export function imageSize(src: string) {
  return sizes.get(src)
}

export function rememberImageSize(src: string, image: HTMLImageElement) {
  if (image.naturalWidth) sizes.set(src, { width: image.naturalWidth, height: image.naturalHeight })
}

// 카드를 넘기기 전에 그림을 받아 크기를 알아 둔다. 그래야 첫 화면부터 제 크기로 그려 튀지 않는다.
export function preloadQuestionImages(questions: Question[]) {
  for (const question of questions) {
    const markdown = [
      question.prompt_markdown,
      question.answer_markdown,
      question.explanation_markdown,
      question.choice_explanation_markdown,
    ].join('\n')
    for (const [, path] of markdown.matchAll(IMAGE_RE)) {
      const src = imageUrl(path)
      if (held.has(src)) continue
      const image = new Image()
      held.set(src, image)
      image.onload = () => rememberImageSize(src, image)
      image.onerror = () => held.delete(src)
      image.src = src
    }
  }
}
