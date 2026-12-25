local module = require("../../../unityjaeger_bolt/src")
export type Shape = module.Shape
export type BoxShape = module.BoxShape
export type SphereShape = module.SphereShape
export type EllipsoidShape = module.EllipsoidShape
export type CapsuleShape = module.CapsuleShape
export type CylinderShape = module.CylinderShape
export type WedgeShape = module.WedgeShape
export type CornerWedgeShape = module.CornerWedgeShape
export type Child = module.Child
export type Composite = module.Composite
export type StaticComposite = module.StaticComposite
export type DynamicComposite = module.DynamicComposite
export type Hull = module.Hull
export type HullShape = module.HullShape
export type Support<T = Shape> = module.Support<T>
export type Tree = module.Tree
export type DynamicTree = module.DynamicTree
export type StaticTree = module.StaticTree
export type DynamicTreeConfig = module.DynamicTreeConfig
return module
