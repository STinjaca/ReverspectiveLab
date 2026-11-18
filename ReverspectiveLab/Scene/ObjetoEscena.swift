//  ObjetoEscena.swift — ReverspectiveLab
//  Qué es un objeto de la escena y qué es una escena.
//
//  Objeto ≠ material. El **objeto** es lo que se invierte junto: su ID va a
//  la foto de ID y de ahí salen los pivotes por objeto. El **material** es
//  cómo se ve cada cara (color, textura, repetición) y no entra en la
//  inversión. Un pasillo es un solo objeto con cinco materiales.

import MetalKit
import simd

// lp> material
/// Cómo se ve una superficie. No influye en la inversión: dos caras con
/// materiales distintos del mismo objeto se invierten juntas.
struct Material {
    /// Color base para Blinn-Phong cuando no hay textura.
    var color: SIMD4<Float> = [1, 1, 1, 1]
    /// Textura del color base, o `nil` para usar `color`.
    var textura: MTLTexture? = nil
    /// Repeticiones de la textura en cada eje de la cara (ver `Uniforms`).
    var uvEscala: SIMD2<Float> = [1, 1]
}

/// Una malla con su posición en el mundo y su material.
struct Superficie {
    let malla: MTKMesh
    let modelo: simd_float4x4   // matriz de la malla al mundo
    let material: Material
}

/// Lo que se invierte junto: un ID y una o más superficies.
struct ObjetoEscena {
    let nombre: String
    let id: UInt16              // lo que se escribe en la foto de ID (0 = fondo)
    let superficies: [Superficie]
}
// lp< material

struct Escena {
    let objetos: [ObjetoEscena]
    let camaraC: Camara         // la cámara fija que toma las fotos
    let luz: SIMD3<Float>       // luz puntual, la misma para las fotos y la pantalla
    /// Aristas y familias de paralelas para el modo debug (R18). Vacías si
    /// la escena no las declara.
    var guias = GuiasEscena()
}
