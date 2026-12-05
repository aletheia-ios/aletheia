//
//  GRDB+Tagged.swift
//  Aletheia
//
//  Created by Angelo Carasig on 4/8/2026.
//

import GRDB
import Tagged

// swift-format-ignore: AvoidRetroactiveConformances
extension Tagged: @retroactive SQLExpressible
where RawValue: SQLExpressible {}

// swift-format-ignore: AvoidRetroactiveConformances
extension Tagged: @retroactive StatementBinding
where RawValue: StatementBinding {}

// swift-format-ignore: AvoidRetroactiveConformances
extension Tagged: @retroactive StatementColumnConvertible
where RawValue: StatementColumnConvertible {}

// swift-format-ignore: AvoidRetroactiveConformances
extension Tagged: @retroactive DatabaseValueConvertible
where RawValue: DatabaseValueConvertible {}
