//
//  Persistence+Functions.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import UIKit
import SQLiteData

@DatabaseFunction(
    as: ((ImageBlobAsset<MaxLongSide2400px>.BytesRepresentation) -> CGSize.JSONRepresentation).self
)
func imageSize(asset: ImageBlobAsset<MaxLongSide2400px>) -> CGSize {
    asset.uiImage().size
}
