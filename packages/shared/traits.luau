local module = require("./.lpm/chief_traits/out/lpm")
export type AttributeKind = module.AttributeKind
export type Attribute = module.Attribute
export type Child = module.Child
export type ChildOptions = module.ChildOptions
export type InfoProperties = module.InfoProperties
export type Info = module.Info
export type Trait = module.Trait
export type Bound = module.Bound
export type InstanceClassName = module.InstanceClassName
export type AttributeValue<Kind> = module.AttributeValue<Kind>
export type InstanceOf<ClassName> = module.InstanceOf<ClassName>
export type InfoOf<Properties> = module.InfoOf<Properties>
export type BoundOf<Info> = module.BoundOf<Info>
return module
