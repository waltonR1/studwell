// 图片和视频共用展示参数；沿用 imagePreset 存储键，不引入第二份取景合同。
export interface ImageCrop {
    x: number;
    y: number;
    zoom: number
}

export interface ImagePresentation {
    desktop?: ImageCrop;
    mobile?: ImageCrop;
    opacity?: number;
    background?: string;
    brightness?: number
}

export interface ImageEffectRule {
    value: number;
    min: number;
    max: number;
    editable: boolean
}

export interface ImageRule {
    label: string;
    fit: 'cover' | 'contain';
    desktopRatio: number;
    mobileRatio: number;
    mobileEditable: boolean;
    minZoom?: number;
    background?: string;
    backgroundEditable?: boolean;
    defaultCrop?: {x:number;y:number;zoom:1};
    maxZoom: number;
    opacity: ImageEffectRule;
    brightness: ImageEffectRule;
    overlay: boolean
}

export interface ImageReference {
    mediaId: string | null;
    presentation?: ImagePresentation
}

export type MediaSelection = string | null | ImageReference
