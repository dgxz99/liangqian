package com.liangqian.server.config;

import com.liangqian.server.pojo.enums.DbEnum;
import org.apache.ibatis.type.JdbcType;
import org.apache.ibatis.type.TypeHandler;

import java.sql.CallableStatement;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.HashMap;
import java.util.Map;

/**
 * 业务枚举通用 MyBatis 类型处理器。
 * <p>
 * 读写均使用 {@link DbEnum#getDbValue()} 的精确字符串值，确保数据库列值与 Flutter 客户端契约一致，
 * 不依赖 Java 枚举常量命名习惯。
 *
 * @param <E> 实现 {@link DbEnum} 的枚举类型
 */
public class DbEnumTypeHandler<E extends Enum<E> & DbEnum> implements TypeHandler<E> {

    private final Class<E> enumType;
    private final Map<String, E> dbValueMapping;

    /**
     * 构造枚举类型处理器
     *
     * @param enumType 枚举类型
     */
    public DbEnumTypeHandler(Class<E> enumType) {
        this.enumType = enumType;
        this.dbValueMapping = new HashMap<>();
        for (E item : enumType.getEnumConstants()) {
            dbValueMapping.put(item.getDbValue(), item);
        }
    }

    @Override
    public void setParameter(PreparedStatement ps, int i, E parameter, JdbcType jdbcType) throws SQLException {
        if (parameter == null) {
            ps.setNull(i, java.sql.Types.VARCHAR);
            return;
        }
        ps.setString(i, parameter.getDbValue());
    }

    @Override
    public E getResult(ResultSet rs, String columnName) throws SQLException {
        return fromDbValue(rs.getString(columnName));
    }

    @Override
    public E getResult(ResultSet rs, int columnIndex) throws SQLException {
        return fromDbValue(rs.getString(columnIndex));
    }

    @Override
    public E getResult(CallableStatement cs, int columnIndex) throws SQLException {
        return fromDbValue(cs.getString(columnIndex));
    }

    /**
     * 按数据库字符串值反查枚举
     *
     * @param dbValue 数据库存储值
     * @return 对应枚举实例；dbValue 为 null 时返回 null
     */
    private E fromDbValue(String dbValue) {
        if (dbValue == null) {
            return null;
        }
        E result = dbValueMapping.get(dbValue);
        if (result == null) {
            throw new IllegalArgumentException("未知的 " + enumType.getSimpleName() + " 数据库值: " + dbValue);
        }
        return result;
    }
}
